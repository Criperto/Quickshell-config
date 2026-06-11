# Pendiente: autoVertical → sincronizar direction + animation de workspaces

## Resumen

Cuando `autoVertical` está activo y la imagen es vertical (o el usuario eligió
`direction = "vertical"`), el efecto de parallax de Quickshell se mueve en el
eje Y. Para que la transición entre workspaces de Hyprland se sienta coherente
con eso, vamos a sincronizar dos cosas:

1. La propiedad `direction` en `wallpaper.conf` (para que el botón del ConfigApp
   refleje el estado real).
2. El `style` del `hl.animation({ leaf = "workspaces", ... })` en
   `~/.config/hypr/theme.lua` (para que la animación de Hyprland vaya en el
   mismo eje y sentido que el parallax).

El estado efectivo (lo que determina si la animación va en vertical u
horizontal) se calcula de la misma forma que ya hace `Background.qml`:

```
useVertical = enableParallax
              AND ( direction == "vertical"
                    OR (autoVertical AND imagen vertical (_imgH > _imgW)) )
```

---

## Estado actual del código relevante

### `Background.qml:137-144` (cálculo de `_useVertical` dentro de `wpImage`)

```qml
readonly property bool _useVertical: {
    if (!WallpaperConfig.enableParallax) return false
    if (WallpaperConfig.direction === "vertical") return true
    if (WallpaperConfig.autoVertical && _imgW > 0 && _imgH > _imgW) return true
    return false
}
```

### `~/.config/hypr/theme.lua:91` (línea a editar)

```lua
hl.animation({ leaf = "workspaces",          enabled = true, speed = 7,   bezier = "menu_decel",      style = "slide" })
```

El `style` actualmente es siempre `"slide"`. Hay que cambiarlo dinámicamente a
`"slide"`, `"slidevert"`, `"slide -100%"` o `"slidevert -100%"` según el
estado.

### `wallpaper.conf` actual (referencia)

```
enableParallax = true
zoomPercent = 110
direction = horizontal
autoVertical = true
reverseDirection = false
wallpaperDir = ~/wallpapers
sortOrder = date_desc
recents = ...
```

---

## Diseño general

### Dónde vive cada pieza

| Pieza                          | Archivo                              | Por qué ahí                                                                                                |
|--------------------------------|--------------------------------------|------------------------------------------------------------------------------------------------------------|
| Cálculo de `_useVertical`      | `Background.qml` (ya existe)         | Necesita las dimensiones de la imagen del monitor, que solo conoce el Scope por pantalla.                  |
| Publicación al singleton       | `Background.qml` (cambio nuevo)      | El Scope del monitor primario publica su `_useVertical` a `WallpaperConfig`.                               |
| Estado global + Process        | `WallpaperConfig.qml` (cambio nuevo) | Singleton: una sola instancia. Evita la race condition multi-monitor que tendría un Process por pantalla.  |
| Cálculo del style string       | `WallpaperConfig.qml`                | Encapsula la lógica de mapeo eje + reverse → string.                                                       |
| Edición de `theme.lua`         | `WallpaperConfig.qml` (Process)      | `sed -i` + `hyprctl reload`. Misma pieza que el Process, porque necesita el string ya calculado.            |

### Por qué el `Process` NO va dentro de `Background.qml` ni de `wpImage`

`Background.qml` está envuelto en `Variants { model: Quickshell.screens }`
(línea 22-24). Eso significa que si metemos un `Process` adentro, se crea **uno
por monitor**. Con dos monitores con aspect ratio distinto, los dos procesos
pelearían por escribir `theme.lua` y disparar `hyprctl reload` — last-writer
wins, reloads duplicados, condiciones de carrera.

El `Process` tiene que estar en el singleton `WallpaperConfig.qml`. Una sola
instancia para todo el shell.

### Cuál monitor "manda"

El parallax es per-monitor (cada pantalla tiene su propio `wpImage`), pero
`theme.lua` es global. Hay que elegir un monitor como fuente de verdad para
decidir el eje de la animación.

**Decisión**: el monitor cuyo `modelData === Quickshell.screens[0]` publica su
`_useVertical` a `WallpaperConfig`. El resto de los monitores NO publican
(solo usan su `_useVertical` local para su propio parallax).

Si el usuario tiene wallpapers con aspect ratio distinto en pantallas
distintas, la animación de Hyprland va a seguir al monitor primario. Los otros
monitores van a hacer su parallax local correctamente, pero la transición de
Hyprland entre workspaces no va a coincidir con el eje de los monitores
secundarios. Esto es un trade-off explícito — la alternativa sería elegir
"monitor con mayoría vertical" o hacer configurable, pero excede el alcance.

### Fuente de verdad única

`WallpaperConfig` expone una nueva property `effectiveAxis: "horizontal"` (o
`"vertical"`). El handler de cambio de `_useVertical` en el monitor primario
escribe en ella. El Process que edita `theme.lua` y el `saveConfig()` que
actualiza `direction` miran esta property, no `_useVertical` directamente.

---

## Cambio 1: `WallpaperConfig.qml` — agregar estado, cálculo, Process y debounce

### 1.1 Property nueva: `effectiveAxis`

Agregar dentro del `Singleton { id: root ... }`, cerca de las otras properties
de estado (línea 78-85):

```qml
// Eje efectivo del parallax en el monitor primario.
// "horizontal" | "vertical". Lo actualiza Background.qml (monitor primario).
// El Process que edita theme.lua y la sincronización de direction
// observan esta property, NO _useVertical directamente.
property string effectiveAxis: "horizontal"

// Último style aplicado a theme.lua, para evitar escrituras/redundant reloads.
property string _lastAppliedStyle: ""

// Style que se aplicaría AHORA, sin filtrar. Sirve para que la lógica
// de debounce sepa qué escribir cuando se estabilice el valor.
readonly property string _desiredStyle: {
    var axis = root.effectiveAxis
    var rev  = root.reverseDirection
    var base = (axis === "vertical") ? "slidevert" : "slide"
    return rev ? (base + " -100%") : base
}
```

### 1.2 Property nueva: `effectiveAxis` solo se publica desde el monitor primario

Eso lo gateamos desde `Background.qml` (ver Cambio 2). El singleton no
necesita saber qué monitor es el primario: simplemente lee/escribe la
property.

### 1.3 Function helper: aplicar el style a `theme.lua`

Agregar como function del Singleton:

```qml
// Aplica el style deseado a theme.lua. Llamar solo cuando cambió
// (chequear _lastAppliedStyle != _desiredStyle).
// El debounceTimer se reinicia en cada llamada; al estabilizarse, se ejecuta.
function _scheduleStyleApply() {
    styleDebounce.restart()
}

Timer {
    id: styleDebounce
    interval: 400          // coalesce cambios rápidos (scroll de wallpapers, etc.)
    repeat: false
    onTriggered: {
        var s = root._desiredStyle
        if (s === root._lastAppliedStyle) return
        root._lastAppliedStyle = s
        var home = Quickshell.env("HOME")
        // Construir comando. Se usa /bin/sh -c con la regex anclada a
        // `leaf = "workspaces"` para no tocar otras hl.animation() del archivo.
        // -i.bak crea un backup theme.lua.bak antes de modificar.
        // && hyprctl reload solo corre si sed tuvo éxito.
        themeStyleProc.command = ["/bin/sh", "-c",
            "F=\"" + home + "/.config/hypr/theme.lua\"; " +
            "if [ ! -f \"$F\" ]; then " +
            "  echo \"[wallpaper] theme.lua no existe en $F\" >&2; exit 1; " +
            "fi; " +
            // Primero verificar que existe la línea objetivo.
            // Si no existe, no tocar el archivo (no inventar la línea).
            "if ! grep -q 'leaf = \"workspaces\"' \"$F\"; then " +
            "  echo \"[wallpaper] hl.animation workspaces no encontrada en $F\" >&2; exit 1; " +
            "fi; " +
            // Comprobar si el valor YA es el deseado. Si sí, no hacer nada
            // (evita hyprctl reload innecesario).
            // NOTA: el valor de `s` se interpola en JS (+ s +), no como variable
            // shell ($s), porque `s` es una variable QML/JS y el script shell
            // no tiene ningún assignment s=... — usar $s daría string vacío.
            "if grep -qE 'leaf = \"workspaces\"[^}]*style = \"" + s + "\"' \"$F\"; then " +
            "  echo \"[wallpaper] style ya es " + s + ", no-op\"; exit 0; " +
            "fi; " +
            // Aplicar el cambio. La regex usa ( ) como grupos capturados
            // (con -E de sed) y \1...\2 como backrefs en el reemplazo.
            "sed -i.bak -E 's/(leaf = \"workspaces\"[^}]*style = \")[^\"]*(\"[^}]*})/\\1" + s + "\\2/' \"$F\" " +
            "  && hyprctl reload " +
            "  && echo \"[wallpaper] theme.lua style -> " + s + "\" " +
            "  || echo \"[wallpaper] sed/reload falló\" >&2"
        ]
        themeStyleProc.running = true
    }
}

Process {
    id: themeStyleProc
    command: ["/bin/sh", "-c", "true"]   // noop inicial
    running: false
    stdout: SplitParser { onRead: line => console.log(line) }
    stderr: SplitParser { onRead: line => console.warn(line) }
    onExited: function(exitCode) {
        if (exitCode !== 0) {
            console.warn("[wallpaper] themeStyleProc exit=" + exitCode)
            // Si falló, resetear _lastAppliedStyle para que el próximo
            // intento reintente. (Puede haber sido un fallo transitorio
            // de hyprctl reload, etc.)
            root._lastAppliedStyle = ""
        }
    }
}
```

### 1.4 Handlers que disparan el debounce

Agregar cerca de los otros `onXChanged` del singleton (línea 117-124):

```qml
onEffectiveAxisChanged:    _scheduleStyleApply()
onReverseDirectionChanged: _scheduleStyleApply()
```

Nota: NO llamar `_scheduleStyleApply()` desde `onDirectionChanged` ni
`onEnableParallaxChanged` ni `onAutoVerticalChanged` directamente. Esos
cambios se reflejan via `effectiveAxis` (que es el observable único). El
Background.qml (Cambio 2) es el que actualiza `effectiveAxis` cuando
cambia `_useVertical`.

### 1.5 Aplicar el style al iniciar

Al arrancar, el `_lastAppliedStyle` está vacío y el `effectiveAxis` está en
`"horizontal"`. Si la imagen vertical aún no cargó, no pasa nada. Cuando
cargue y el monitor primario publique `effectiveAxis = "vertical"`, se
dispara el handler y se aplica.

Si por algún motivo necesitamos forzar la sincronización al inicio (por
ejemplo, si el usuario tenía `theme.lua` con `style = "slidevert"` de una
sesión anterior con wallpaper vertical, y ahora arrancó con wallpaper
horizontal pero el archivo quedó "sucio"), el debounce con `interval: 400` se
disparará cuando `effectiveAxis` cambie, y el grep de "ya es X" detectará
la incoherencia y la arreglará. OK.

Si querés ser extra defensivo, podés agregar un `Timer` de 1500ms post-load
que llame `_scheduleStyleApply()` una vez. Pero el comportamiento normal ya
lo cubre, así que es opcional.

---

## Cambio 2: `Background.qml` — publicar `_useVertical` desde el monitor primario

### 2.1 Identificar el monitor primario

`Background.qml` está dentro de `Variants { model: Quickshell.screens }`. Cada
instancia del Scope interno tiene `modelData` apuntando a su `ShellScreen`.

Agregar (cerca de las otras readonly properties del Scope, línea 30-37):

```qml
// ¿Es esta la instancia del monitor primario? Lo es si su modelData
// es el primer screen del array de Quickshell.
// Esto se usa para publicar _useVertical al singleton sin causar
// race conditions con otros monitores.
readonly property bool _isPrimary: {
    var screens = Quickshell.screens ?? []
    return screens.length > 0 && screens[0] === modelData
}
```

### 2.2 Publicar al singleton cuando cambia `_useVertical`

Agregar DENTRO de `wpImage` (es donde está `_useVertical` como readonly
property), debajo del bloque de `_useVertical` (línea 144):

```qml
// Publicar el eje efectivo al singleton SOLO si esta instancia es
// el monitor primario. Los otros monitores no publican, usan su
// _useVertical local para su propio parallax.
on_useVerticalChanged: {
    if (!bgScope._isPrimary) return
    WallpaperConfig.effectiveAxis = _useVertical ? "vertical" : "horizontal"
}
```

Eso es todo. No hay Process ni sed acá. El singleton se encarga.

### 2.3 Por qué no publicar `reverseDirection` desde acá

`reverseDirection` ya es una property global de `WallpaperConfig` (se persiste
en `.conf` y la edita el usuario desde ConfigApp). El singleton ya escucha su
cambio. No hace falta publicarlo desde Background.

---

## Cambio 3: sincronizar `direction` con el eje efectivo (opcional, con caveats)

### 3.1 El problema original

Con `autoVertical=true` y una imagen vertical, `_useVertical` es `true` pero
`direction` sigue siendo `"horizontal"`. El botón de dirección en ConfigApp
muestra "horizontal" mientras el visual va en vertical. Inconsistencia.

### 3.2 Alternativa recomendada: NO mutar `direction`

**Mostrar el "eje efectivo" como subtexto del campo `direction` en el
ConfigApp**, sin tocar el valor persistido. El usuario ve:

```
[horizontal] [vertical]   ← preference
Eje efectivo: vertical (auto)
```

Ventajas:
- No muta la preferencia del usuario.
- Es reversible: el usuario siempre puede forzar `direction` sin que se
  sobrescriba.
- Cero I/O adicional.

Implementación: agregar un Text debajo de los botones de direction en
`SchemaForm.qml` (buscar el caso `enumField` para `direction`). El Text
lee `WallpaperConfig.effectiveAxis` y muestra "Eje efectivo: {axis}" o
"Eje efectivo: {axis} (auto)" según corresponda. Esto se puede hacer
después, no bloquea el cambio de Hyprland.

### 3.3 Si igual querés sincronizar `direction`

**Agregar un flag opt-in en `wallpaper.conf`**:

```ini
# Si autoVertical detecta imagen vertical, sobreescribe direction = "vertical".
syncDirectionWithAuto = false
```

Por defecto `false` (no sincroniza). El usuario lo activa si quiere el
comportamiento "mágico".

**Implementación** (solo si el flag está activo):

```qml
// En WallpaperConfig.qml, agregar handler:
onSyncDirectionWithAutoChanged: {
    // Si se desactivó el flag, no tocar direction.
    if (!syncDirectionWithAuto) return
    _applyDirectionSync()
}

onEffectiveAxisChanged: {
    _scheduleStyleApply()  // ya está
    if (syncDirectionWithAuto) _applyDirectionSync()
}

function _applyDirectionSync() {
    if (!syncDirectionWithAuto) return
    if (effectiveAxis === "vertical" && direction !== "vertical") {
        direction = "vertical"   // onDirectionChanged -> saveConfig()
    } else if (effectiveAxis === "horizontal" && direction !== "horizontal") {
        direction = "horizontal"
    }
}
```

**Edge case a documentar**: si el usuario setea `direction = "horizontal"` con
`syncDirectionWithAuto = true` y la imagen es vertical, el sync lo va a
sobrescribir a "vertical" en el siguiente cambio de `_useVertical` (o de
imagen). El usuario tiene que apagar el flag para tener control manual.

---

## Detalles de la regex de sed

### Comando final (sin QML escaping, para entender qué corre)

```sh
F="$HOME/.config/hypr/theme.lua"
if [ ! -f "$F" ]; then
    echo "[wallpaper] theme.lua no existe" >&2
    exit 1
fi
if ! grep -q 'leaf = "workspaces"' "$F"; then
    echo "[wallpaper] línea hl.animation workspaces no encontrada" >&2
    exit 1
fi
# Detección de "ya es el valor deseado" (evita reload innecesario)
# Se busca el patrón exacto: leaf = "workspaces" ... style = "<valor>"
# En el código QML real, "slidevert -100%" se interpola via JS (+ s +),
# NO via variable shell ($s) — el script shell no tiene un assignment s=... .
if grep -qE 'leaf = "workspaces"[^}]*style = "slidevert -100%"' "$F"; then
    echo "[wallpaper] style ya es slidevert -100%, no-op"
    exit 0
fi
sed -i.bak -E 's/(leaf = "workspaces"[^}]*style = ")[^"]*("[^}]*})/\1slidevert -100%\2/' "$F" \
    && hyprctl reload \
    && echo "[wallpaper] theme.lua style -> slidevert -100%" \
    || echo "[wallpaper] sed/reload falló" >&2
```

### Anatomía de la regex

```
s/(leaf = "workspaces"[^}]*style = ")[^"]*("[^}]*})/\1NEWSTYLE\2/
```

- `-E` activa extended regex → `(` y `)` son grupos capturados (sin
  backslash).
- `leaf = "workspaces"` ancla a la línea correcta. NO matchea otras
  `hl.animation({ leaf = "windows", ... })`.
- `[^}]*` consume todo hasta el `}` final, excepto otro `}`. Funciona porque
  la línea no tiene `}` intermedio.
- `style = "` matchea literalmente hasta la comilla de apertura del valor.
- `[^"]*` captura el valor actual del style (puede ser `slide`, `slidevert`,
  `slide -100%`, etc., ninguno tiene `"` adentro).
- `("[^}]*})` captura la comilla de cierre + `...})` para preservar el
  resto de la línea.
- `\1NEWSTYLE\2` reemplaza con el nuevo style, conservando el resto de la
  estructura intacta.

### Compatibilidad

- GNU sed (Linux): `-i.bak` y `-E` funcionan. ✓
- BSD sed (macOS): sintaxis distinta, no soportado acá. El usuario está en
  Linux (verificado por env), así que OK.

### Backup automático

`sed -i.bak` deja un `theme.lua.bak` en el mismo directorio. Si algo sale
mal, restaurar con `cp theme.lua.bak theme.lua`. La presencia del `.bak`
no molesta a Hyprland (es un archivo adicional, no es cargado).

Si el `sed` corre varias veces, cada uno sobreescribe el `.bak` con el
estado anterior. Si querés preservar históricos, cambiar a `-i.bak.$(date
+%s)`. Para el alcance de este cambio, un solo `.bak` rotativo es
suficiente.

---

## Manejo de errores y robustez

### Qué pasa si `theme.lua` no existe

El `if [ ! -f "$F" ]` lo detecta y loguea un warning. El Process exit code
es 1. El handler `onExited` en Quickshell loguea y resetea `_lastAppliedStyle`
para que el próximo intento funcione si el archivo aparece.

### Qué pasa si la línea `hl.animation({ leaf = "workspaces", ... })` no existe

El `if ! grep -q 'leaf = "workspaces"'` lo detecta. El Process exit code es
1. Log: "línea hl.animation workspaces no encontrada". No se toca el archivo.

Esto puede pasar si el usuario customizó `theme.lua` y borró esa animación.
No es nuestro trabajo reconstruirla — solo avisamos.

### Qué pasa si `sed` no matchea (regex rota)

`sed` siempre retorna 0 si el comando es sintácticamente válido, incluso si
no hubo match. Para detectarlo, se puede agregar `grep` post-sed:

```sh
# Verificar que el archivo AHORA tiene el valor deseado
if ! grep -E 'leaf = "workspaces"[^}]*style = "NEWSTYLE"' "$F" >/dev/null; then
    echo "[wallpaper] sed no aplicó el cambio, regex probablemente rota" >&2
    exit 1
fi
```

Pero el comando actual en el Process ya hace la verificación pre-sed (el
"ya es X"), y post-sed confía en que el `&&` solo ejecuta `hyprctl reload`
si sed tuvo éxito. Si querés ser paranoico, agregá la verificación post-sed
en una iteración futura.

### Qué pasa si `hyprctl reload` falla

`sed` puede tener éxito pero `hyprctl reload` fallar (ej: el binario no está
en PATH, el daemon de Hyprland no responde). El `&&` lo detecta: el echo de
éxito no se ejecuta, el Process sale con código del comando que falló.

El handler `onExited` resetea `_lastAppliedStyle = ""` para que el próximo
intento (ej: el usuario cambia wallpaper y dispara el debounce) reintente.
El log warn queda en consola.

### Race condition entre cambios rápidos de imagen

El `styleDebounce` con `interval: 400ms` coalesce. Si el usuario scrollea
por el picker y 10 wallpapers pasan en 2 segundos, solo se aplica el estilo
del último (el que quedó después de 400ms de quietud). Cero `sed`/reloads
intermedios.

Si el debounce está corriendo y llega un nuevo cambio, se reinicia. El
anterior se descarta.

### Multi-monitor (ya explicado arriba)

Solo el monitor primario publica a `effectiveAxis`. Los otros monitores
hacen su parallax local sin tocar el singleton. Sin race.

---

## Orden de implementación

1. **Cambio 1.1, 1.2, 1.3, 1.4** en `WallpaperConfig.qml` (property +
   function + Timer + Process + handlers `onXChanged`).
2. **Cambio 2.1, 2.2** en `Background.qml` (`_isPrimary` + handler en
   `wpImage`).
3. Probar:
   - Wallpaper vertical con `autoVertical=true` → abrir el picker, aplicar
     una imagen vertical → verificar que `theme.lua` cambió a
     `style = "slidevert"`. Cambiar a una horizontal → verificar que volvió
     a `style = "slide"`.
   - Activar `reverseDirection` en ConfigApp → verificar que el style
     pasó a `"slide -100%"` o `"slidevert -100%"` según corresponda.
   - Wallpaper con `enableParallax = false` → style siempre `"slide"` (o
     `"slide -100%"` si reverse activo).
4. (Opcional, después) **Cambio 3.2 o 3.3** para sincronizar `direction` en
   `wallpaper.conf` o mostrar el effective axis en la UI.

---

## Resumen de archivos modificados

| Archivo                              | Cambios                                                                                  |
|--------------------------------------|------------------------------------------------------------------------------------------|
| `~/.config/quickshell/Singletons/WallpaperConfig.qml` | + property `effectiveAxis` <br> + readonly `_desiredStyle` <br> + Timer `styleDebounce` <br> + Process `themeStyleProc` <br> + handlers `onEffectiveAxisChanged` / `onReverseDirectionChanged` |
| `~/.config/quickshell/Background.qml` | + readonly `_isPrimary` en el Scope <br> + `on_useVerticalChanged` en `wpImage` que publica a `WallpaperConfig.effectiveAxis` (solo si `_isPrimary`) |
| `~/.config/quickshell/config/wallpaper.conf` | (opcional) + key `syncDirectionWithAuto` si se implementa el Cambio 3.3             |
| `~/.config/hypr/theme.lua`           | (modificado en runtime por sed, no a mano) — se crea `theme.lua.bak`                    |

---

## Pruebas manuales (checklist)

- [ ] Al abrir el shell con `autoVertical=true` y wallpaper vertical,
      `theme.lua` termina con `style = "slidevert"`.
- [ ] Al aplicar un wallpaper horizontal, `style` vuelve a `"slide"`.
- [ ] Al desactivar `enableParallax` en ConfigApp, `style` queda en
      `"slide"` (no `"slidevert"`).
- [ ] Al activar `reverseDirection` con imagen vertical, `style` pasa a
      `"slidevert -100%"`.
- [ ] Al activar `reverseDirection` con imagen horizontal, `style` pasa a
      `"slide -100%"`.
- [ ] Al desactivar `reverseDirection`, el sufijo ` -100%` desaparece.
- [ ] Scrollear 10 wallpapers en el picker en 2 segundos genera **un solo**
      `hyprctl reload` (verificar con `journalctl --user -u hyprland.service
      -f` o contando logs).
- [ ] Con dos monitores y wallpapers de aspect ratio distinto, la
      animación refleja el monitor primario (verificar abriendo un
      workspace a la vez en cada monitor).
- [ ] Si `theme.lua` se borra manualmente, el Process loguea warning y
      `_lastAppliedStyle` queda vacío para reintentar.
- [ ] Si el usuario edita `theme.lua` y elimina la línea `hl.animation
      { leaf = "workspaces", ... }`, el Process loguea warning y no
      toca el archivo.
- [ ] `theme.lua.bak` existe y refleja el estado anterior a la última
      edición.

---

## Edge cases que NO se manejan (documentar, no implementar)

1. **Multi-monitor con aspect ratios distintos**: la animación sigue al
   primario. Los secundarios tienen su parallax local, pero su
   transición de Hyprland puede no coincidir visualmente.

2. **Gesto de 3 dedos (`hl.gesture` en `input.lua`)**: la dirección del
   gesto es independiente del estilo de animación. El usuario puede
   querer navegar horizontalmente y que la imagen haga parallax
   vertical. No tocamos `input.lua` desde acá — el gesto lo configura
   el usuario a mano.

3. **`gaps_workspaces = 50`** en `theme.lua:19`: en vertical puede
   generar un gap grande arriba/abajo de la imagen durante la
   transición. Si molesta, el usuario puede bajarlo manualmente.

4. **El usuario ya tenía una animación de workspaces custom con
   parámetros no estándar** (ej: `speed = 10` en vez de `7`): la
   regex preserva todo lo que está fuera de `style = "..."`, así que
   `speed`, `bezier`, `enabled` quedan intactos. ✓

5. **Reordenar la línea**: si el usuario tiene
   `style = "slide", bezier = "menu_decel"` (style antes que bezier),
   la regex matchea igual porque `[^}]*` es glotón y captura todo
   entre `leaf = "workspaces"` y `style = "..."`. Pero el `[^}]*`
   posterior a la comilla de cierre también es glotón, así que no
   hay problema. Verificado mentalmente.
