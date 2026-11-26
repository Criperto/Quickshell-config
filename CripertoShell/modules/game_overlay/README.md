# GameOverlay

Overlay para juegos integrado en CripertoShell (`GameOverlayApplet`), invocado vía IPC sin lanzar una instancia separada.

## Uso

```bash
# Abrir / alternar el overlay
qs -c CripertoShell ipc call gameOverlay toggle
qs -c CripertoShell ipc call gameOverlay show
qs -c CripertoShell ipc call gameOverlay hide

# Cerrar
ESC  →  cierra menú abierto (si hay), o cierra el overlay
Clic en fondo semitransparente  →  igual que ESC
↑ ↓  →  navegar íconos del sidebar
Enter  →  abrir primer menú si ninguno está activo
```

## Posición del sidebar

Configurable desde Ajustes → General → Game Overlay (`GeneralConfig.gameOverlaySide`, `left` o `right`, por defecto `left`) y persistido en `~/.config/cripertoshell/`.

## Íconos requeridos

En `~/.config/quickshell/icons/`:
- `battery.svg`
- `power-saver.svg`
- `bolt.svg`

## Filosofía de diseño (basada en RecordingMenu)

Todos los submenús deben seguir el estilo de `RecordingMenu.qml`, que es el diseño de referencia.

### Colores y estados de botones/toggles

| Estado | Color fondo | Color borde | Ancho borde |
|--------|-------------|-------------|-------------|
| Normal (inactivo) | `Qt.rgba(Theme.accent.r, .g, .b, 0.14)` | `Qt.rgba(Theme.accent.r, .g, .b, 0.35)` | `1.5` |
| Activo / encendido | `Theme.color2` | `Theme.color2` | `1.5` |
| Foco teclado (`kbFocused`) | sin cambio | `Theme.accent` | `2` |

> El foco de teclado siempre sobreescribe el color del borde con `Theme.accent` y ancho `2`, independientemente del estado activo/inactivo.

### Formas

- **Botones principales** (acción primaria, ancho completo): `height: 62`, `radius: 12`.
- **Toggles lado a lado** (fila de dos botones): `height: 62`, `radius: 12`, cada uno `(parent.width - spacing) / 2`.
- **Botones compactos** (iconos, inline): `width: 32`, `height: 32`, `radius: 8` (cuadrado con esquinas redondeadas, nunca círculo).

### Sliders

- Riel de fondo: `Qt.rgba(Theme.foreground.r, .g, .b, 0.12)`, `height: 6`, `radius: 3`.
- Riel de progreso: `Theme.accent` (igual para todos los sliders).
- Riel de progreso cuando muted/deshabilitado: `Qt.rgba(Theme.foreground.r, .g, .b, 0.12)` (igual al fondo → visualmente invisible).
- Thumb: `width: 14`, `height: 14`, `radius: 7`. Color: `Theme.foreground` en reposo, `Theme.accent` cuando el slider está activo con teclado.
- DragHandler: usar siempre `track.mapFromScene(centroid.scenePosition).x` para evitar que el thumb se "pegue" a 0% o 100%.

### Animaciones

```qml
Behavior on color        { ColorAnimation { duration: 180 } }
Behavior on border.color { ColorAnimation { duration: 130 } }
```

### Highlights de teclado (items de lista / filas)

```qml
color: _kbFocused
    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12)
    : (hov.containsMouse
        ? Qt.rgba(Theme.foreground.r, Theme.foreground.g, Theme.foreground.b, 0.06)
        : "transparent")
border.color: _kbFocused ? Theme.accent : "transparent"
border.width: 1.5
```

### Navegación ←/→ entre elementos side-by-side

Cuando hay dos elementos en la misma fila (ej. slider + botón mute), se puede navegar entre ellos con ←/→ sin salir del submenú. Solo aceptar el evento si el movimiento es hacia adentro; si ya estamos en el borde, no aceptar para que el padre gestione el foco.

```qml
} else if (event.key === Qt.Key_Right) {
    if (keyIndex === SLIDER_IDX) { keyIndex = MUTE_IDX; event.accepted = true }
    // borde derecho: no aceptar → sube al padre
} else if (event.key === Qt.Key_Left) {
    if (keyIndex === MUTE_IDX) { keyIndex = SLIDER_IDX; event.accepted = true }
    // borde izquierdo: no aceptar → padre cierra el panel
}
```

## Agregar un nuevo menú

1. Crear `MiMenu.qml` dentro de `modules/game_overlay/` usando `import CripertoShell 1.0`.
2. Registrarlo en `modules/game_overlay/qmldir` y agregar una entrada en `GameOverlay.qml` dentro de `menuItems`:
   ```qml
   { icon: "mi-icono", label: "Mi Menú", source: Qt.resolvedUrl("MiMenu.qml") }
   ```
3. Recargar el shell (`qs-reload`).

## Input de teclado en un .qml hijo

### Cómo funciona el foco

El padre (`GameOverlay.qml`) reenvía todas las teclas al hijo cuando `inputInChild === true`:

```qml
Keys.forwardTo: w.inputInChild && menuLoader.item ? [menuLoader.item] : []
```

El hijo recibe los eventos **primero**. Si el hijo llama `event.accepted = true`, el padre **no lo procesa**. Si el hijo no acepta, el evento **sube al padre**, que lo interpreta así:

| Tecla (side=left) | Acción en el padre |
|-------------------|--------------------|
| `←` (closeKey)    | Devuelve el foco al sidebar |
| `→` (openKey)     | No hace nada extra |
| `↑` / `↓`         | Ignoradas si `inputInChild` |

> Con `side=right` los roles de `←` y `→` se invierten.

### Propiedad obligatoria en el hijo

El padre bindea `inputFocused` automáticamente al cargar el hijo. Hay que declararla:

```qml
Item {
    id: myMenu
    property bool inputFocused: true  // el padre la sobreescribe vía Qt.binding
    property int  keyIndex: 0         // índice del elemento actualmente seleccionado
}
```

### Regla central: cuándo aceptar un evento

```
event.accepted = true   → el hijo consume el evento (el padre no lo ve)
// no tocar accepted    → el evento sube al padre (comportamiento por defecto)
```

**La regla de los bordes:** nunca aceptes `←` o `→` si el movimiento saldría del hijo. Así el padre puede recuperar el foco o cerrar el panel naturalmente.

### Patrón de navegación 2D

Para layouts con botones side-by-side y lista vertical debajo:

```
[ Botón principal  (idx 0)         ]
[ botón izq (idx 1) ] [ btn der (idx 2) ]
[ Item lista (idx 3)               ]
[ Item lista (idx 4) ...           ]
```

```qml
Keys.onPressed: event => {
    var count   = myMenu.items.length
    var hasMore = count > 0

    if (event.key === Qt.Key_Down) {
        if      (keyIndex === 0)                    keyIndex = 1
        else if (keyIndex === 1 || keyIndex === 2)  keyIndex = hasMore ? 3 : 0
        else { var n = keyIndex + 1; keyIndex = (n < 3 + count) ? n : 0 }
        event.accepted = true

    } else if (event.key === Qt.Key_Up) {
        if      (keyIndex === 0)                    keyIndex = hasMore ? (3 + count - 1) : 2
        else if (keyIndex === 1 || keyIndex === 2)  keyIndex = 0
        else if (keyIndex === 3)                    keyIndex = 1
        else                                        keyIndex = keyIndex - 1
        event.accepted = true

    } else if (event.key === Qt.Key_Right) {
        if (keyIndex === 1) { keyIndex = 2; event.accepted = true }
        // borde derecho: no aceptar → sube al padre

    } else if (event.key === Qt.Key_Left) {
        if (keyIndex === 2) { keyIndex = 1; event.accepted = true }
        // borde izquierdo: no aceptar → padre cierra el panel

    } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Space) {
        // activar elemento keyIndex
        event.accepted = true
    }
    // Qt.Key_Escape: nunca aceptar → el padre lo maneja para cerrar el overlay
}
```

### Resumen de reglas por tecla

| Tecla | Cuándo aceptar |
|-------|----------------|
| `↑` / `↓` | Siempre (movimiento vertical es propiedad del hijo) |
| `←` | Solo si hay un elemento a la izquierda dentro del hijo |
| `→` | Solo si hay un elemento a la derecha dentro del hijo |
| `Enter` / `Space` | Siempre |
| `Escape` | Nunca (el padre lo maneja) |

## Estructura

```
modules/game_overlay/
├── qmldir                      ← registro de componentes del módulo
├── GameOverlayApplet.qml       ← ciclo de vida, LazyLoader e IpcHandler ("gameOverlay")
├── GameOverlaySessionState.qml ← estado de sesión, pantalla objetivo y orden de menús
├── GameOverlay.qml             ← ventana principal (sidebar + panel)
├── AudioMenu.qml               ← control de audio
├── MultimediaMenu.qml          ← controles multimedia MPRIS
├── PowerMenu.qml               ← selector de modo de energía (power-profiles-daemon)
├── RecordingMenu.qml           ← grabación de pantalla
├── SettingsMenu.qml            ← ajustes rápidos del overlay
└── StatsMenu.qml               ← estadísticas de rendimiento
```
