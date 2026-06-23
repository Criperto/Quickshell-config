# Plan de Backend — SettingsMenu del Game Overlay

> **Para la IA que ejecute este plan:** Este documento es instrucciones paso a paso.
> Leé cada sección antes de tocar código. Hacé un commit de git **después de cada tarea**
> completada con un mensaje descriptivo. Si algo no está claro, detenete y reportá.

---

## Resumen de tareas

| # | Toggle | Mecanismo | Complejidad |
|---|---|---|---|
| 1 | WiFi | `Networking.wifiEnabled` (Quickshell) | Baja |
| 2 | Bluetooth | `Bluetooth.defaultAdapter.enabled` (Quickshell) | Baja |
| 3 | Filtro de luz azul | `pgrep`/`pkill hyprsunset` (Process) | Media |
| 4 | Blur | `hyprctl keyword decoration:blur:enabled` (Process) | Media |
| 5 | Animaciones | `hyprctl keyword animations:enabled` (Process) | Media |
| 6 | Posición overlay | Señal QML → reescribir `side.txt` en GameOverlay | Media |

---

## Antes de empezar

```bash
cd ~/.config/quickshell
git status          # asegurate de tener todo commiteado
git checkout -b feat/settings-backend
```

---

## Arquitectura general

El `SettingsMenu.qml` vive dentro del game overlay, que se ejecuta como un proceso
separado (`qs -p ~/.config/quickshell/game_overlay`). **No tiene acceso directo a los
singletons del shell principal** (como `WifiState`, `DisplaysState`).

**Solución:** usar la API nativa de Quickshell disponible en cualquier contexto qs
(`Networking`, `Bluetooth`) y `Process` con `hyprctl`/shell commands para el resto.

---

## Imports necesarios en SettingsMenu.qml

Reemplazar la sección de imports actual por:

```qml
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Networking   // ← para WiFi
import Quickshell.Bluetooth    // ← para Bluetooth
import quickshell 1.0
```

---

## Tarea 1 — WiFi

### Leer estado (binding reactivo)

Reemplazar:
```qml
property bool wifiEnabled: false
```
Por:
```qml
property bool wifiEnabled: Networking.wifiEnabled
```

### Toggle

En el `SettingsRow` de WiFi, cambiar `onToggled` a:
```qml
onToggled: Networking.wifiEnabled = !Networking.wifiEnabled
```

El ícono ya usa `wifiEnabled` para cambiar entre `wifi-3.svg` y `wifi-off.svg` — funciona sin cambios.

### Commit
```bash
git add game_overlay/SettingsMenu.qml
git commit -m "feat(overlay): WiFi toggle conectado a Networking.wifiEnabled"
```

---

## Tarea 2 — Bluetooth

### Leer estado (binding reactivo)

Reemplazar:
```qml
property bool btEnabled: false
```
Por:
```qml
property bool btEnabled: Bluetooth.defaultAdapter ? Bluetooth.defaultAdapter.enabled : false
```

### Toggle

En el `SettingsRow` de Bluetooth, cambiar `onToggled` a:
```qml
onToggled: {
    if (Bluetooth.defaultAdapter)
        Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled
}
```

Opcional: deshabilitar el row si no hay adaptador BT:
```qml
// dentro del SettingsRow de Bluetooth (como property extra):
opacity: Bluetooth.defaultAdapter ? 1.0 : 0.4
// el MouseArea ya tiene enabled: true por defecto, agregar:
// enabled: Bluetooth.defaultAdapter !== null
```

### Commit
```bash
git add game_overlay/SettingsMenu.qml
git commit -m "feat(overlay): Bluetooth toggle conectado a Bluetooth.defaultAdapter.enabled"
```

---

## Tarea 3 — Filtro de luz azul (hyprsunset)

`DisplaysState.sunsetEnabled` vive en el shell principal y no es accesible desde el overlay.
La solución es controlar `hyprsunset` directamente con `pgrep`/`pkill`.

### Agregar dentro del `Item` raíz de SettingsMenu.qml:

```qml
// Detectar si hyprsunset está corriendo al cargar
Process {
    id: checkSunsetProc
    running: true
    command: ["bash", "-c", "pgrep -x hyprsunset > /dev/null && echo ON || echo OFF"]
    stdout: SplitParser {
        onRead: line => {
            settingsMenu.blueLightEnabled = line.trim() === "ON"
        }
    }
}

// Toggle hyprsunset
Process {
    id: sunsetToggleProc
    running: false
    property bool targetOn: false
    command: targetOn
        ? ["bash", "-c", "hyprsunset -t 4500 &"]
        : ["bash", "-c", "pkill -x hyprsunset; true"]
}
```

### En el `SettingsRow` de Filtro de luz azul:
```qml
onToggled: {
    sunsetToggleProc.targetOn = !settingsMenu.blueLightEnabled
    sunsetToggleProc.running = true
    settingsMenu.blueLightEnabled = !settingsMenu.blueLightEnabled
}
```

> **Nota:** La temperatura 4500K es razonable. Si el main shell ya maneja
> `hyprsunset` con `DisplaysState`, puede haber conflicto — en ese caso se
> puede coordinarlo leyendo la temperatura de `~/.config/hypr/sunset.conf`.

### Commit
```bash
git add game_overlay/SettingsMenu.qml
git commit -m "feat(overlay): Filtro de luz azul toggle via pgrep/pkill hyprsunset"
```

---

## Tarea 4 — Blur

`hyprctl keyword` aplica el cambio en vivo pero **no persiste** (intencional para "ajustes rápidos").

### Agregar dentro del `Item` raíz:

```qml
// Leer estado inicial de blur
Process {
    id: checkBlurProc
    running: true
    command: [
        "bash", "-c",
        "hyprctl getoption decoration:blur:enabled -j | python3 -c 'import sys,json; print(\"ON\" if json.load(sys.stdin)[\"int\"] else \"OFF\")'"
    ]
    stdout: SplitParser {
        onRead: line => {
            settingsMenu.blurEnabled = line.trim() === "ON"
        }
    }
}

// Toggle blur
Process {
    id: blurToggleProc
    running: false
    property bool targetOn: false
    command: [
        "bash", "-c",
        "hyprctl keyword decoration:blur:enabled " + (targetOn ? "true" : "false")
    ]
}
```

### En el `SettingsRow` de Blur:
```qml
onToggled: {
    blurToggleProc.targetOn = !settingsMenu.blurEnabled
    blurToggleProc.running = true
    settingsMenu.blurEnabled = !settingsMenu.blurEnabled
}
```

> **Si `python3` no está disponible**, alternativa con `jq`:
> ```bash
> hyprctl getoption decoration:blur:enabled -j | jq -r 'if .int == 1 then "ON" else "OFF" end'
> ```

### Commit
```bash
git add game_overlay/SettingsMenu.qml
git commit -m "feat(overlay): Blur toggle via hyprctl keyword decoration:blur:enabled"
```

---

## Tarea 5 — Animaciones

Mismo patrón que blur.

### Agregar dentro del `Item` raíz:

```qml
// Leer estado inicial de animaciones
Process {
    id: checkAnimProc
    running: true
    command: [
        "bash", "-c",
        "hyprctl getoption animations:enabled -j | python3 -c 'import sys,json; print(\"ON\" if json.load(sys.stdin)[\"int\"] else \"OFF\")'"
    ]
    stdout: SplitParser {
        onRead: line => {
            settingsMenu.animationsEnabled = line.trim() === "ON"
        }
    }
}

// Toggle animaciones
Process {
    id: animToggleProc
    running: false
    property bool targetOn: false
    command: [
        "bash", "-c",
        "hyprctl keyword animations:enabled " + (targetOn ? "true" : "false")
    ]
}
```

### En el `SettingsRow` de Animaciones:
```qml
onToggled: {
    animToggleProc.targetOn = !settingsMenu.animationsEnabled
    animToggleProc.running = true
    settingsMenu.animationsEnabled = !settingsMenu.animationsEnabled
}
```

### Commit
```bash
git add game_overlay/SettingsMenu.qml
git commit -m "feat(overlay): Animaciones toggle via hyprctl keyword animations:enabled"
```

---

## Tarea 6 — Posición del overlay (Izquierda / Derecha)

Este es el más complejo: el cambio debe persistir en `side.txt` y propagarse a
todos los `GameOverlay` activos (uno por pantalla).

### Arquitectura del flujo

```
SettingsMenu.qml
    ↓  signal sideChangeRequested(newSide)
GameOverlay.qml
    ↓  escribe side.txt (solo si isPrimary)
shell.qml
    ↓  FileView re-evalúa side property → propaga a todos los GameOverlay
Todos los PanelWindow se reposicionan
```

### Paso 6a — Señal en SettingsMenu.qml

Agregar junto a las otras propiedades del `Item` raíz:
```qml
signal sideChangeRequested(string newSide)
```

Cambiar el `onToggled` del `SettingsRow` de Posición:
```qml
onToggled: {
    var newSide = settingsMenu.overlaySide === "left" ? "right" : "left"
    settingsMenu.overlaySide = newSide
    settingsMenu.sideChangeRequested(newSide)
}
```

Inicializar `overlaySide` desde el padre (ver paso 6c):
```qml
// Cambiar de:
property string overlaySide: "left"
// A: (binding que se puede romper desde el padre)
property string overlaySide: "left"   // el padre lo sobreescribe via Binding
```

### Paso 6b — Conectar la señal en GameOverlay.qml

Buscar en `GameOverlay.qml` el `Repeater` o `Loader` que instancia los menús
(buscar `menuPreloader` o similar). Donde se crea o conecta el item de SettingsMenu,
agregar un `Connections`:

```qml
// Buscar el Loader o el item correspondiente a SettingsMenu.qml
// y agregar DENTRO de GameOverlay.qml:

Connections {
    target: {
        // Encontrar el item del SettingsMenu en el preloader
        for (var i = 0; i < w.menuItems.length; i++) {
            var src = w.menuItems[i].source.toString()
            if (src.includes("SettingsMenu.qml")) {
                var loader = menuPreloader.itemAt(i)
                return loader ? loader.item : null
            }
        }
        return null
    }
    function onSideChangeRequested(newSide) {
        if (!w.isPrimary) return    // solo la pantalla primaria escribe
        // Reusar saveProc existente (línea ~53 de GameOverlay.qml)
        var orderPart = w.menuItems.map(function(item) {
            return item.source.toString().split("/").pop()
        }).join(",")
        saveProc.command = [
            "bash", "-c",
            "printf '%s\\n%s\\n' '" + newSide + "' '" + orderPart + "' > '" + w.sideFilePath + "'"
        ]
        saveProc.running = true
    }
}
```

### Paso 6c — Binding de overlaySide → w.side

Dentro del bloque que muestra el `SettingsMenu` (dentro del `Loader` o `Repeater`),
agregar un `Binding` para mantener `overlaySide` sincronizado con el side actual:

```qml
Binding {
    target: settingsLoader.item   // el item del SettingsMenu
    property: "overlaySide"
    value: w.side
    when: settingsLoader.item !== null
}
```

### shell.qml — ya funciona

`shell.qml` ya tiene `FileView` que relee `side.txt` y la property `side` se
re-evalúa automáticamente, propagándose a todos los `GameOverlay` vía el
`Variants` + binding existente. **No hay nada que cambiar en shell.qml.**

### Commit
```bash
git add game_overlay/SettingsMenu.qml game_overlay/GameOverlay.qml
git commit -m "feat(overlay): Posición overlay persiste en side.txt via sideChangeRequested"
```

---

## Limpieza final

Eliminar la property `wifiEnabled: false` y `btEnabled: false` del bloque de
"Estado (placeholders)" ya que ahora son bindings reactivos.

```bash
git add game_overlay/SettingsMenu.qml
git commit -m "chore(overlay): eliminar properties placeholder reemplazadas por bindings reales"
```

---

## Commit final

```bash
git push origin feat/settings-backend
# Abrir PR describiendo los 6 toggles implementados
```

---

## Verificación manual

| Toggle | Cómo verificar |
|---|---|
| WiFi | `nmcli radio wifi` en terminal |
| Bluetooth | `bluetoothctl show` → `Powered: yes/no` |
| Luz azul | Visual (pantalla más cálida) + `pgrep hyprsunset` |
| Blur | Abrir ventana translúcida y verificar efecto |
| Animaciones | Mover/abrir ventana — debe perder la animación |
| Posición | Cerrar y reabrir el overlay — debe aparecer en el otro lado |

---

## Advertencias importantes

- `hyprctl keyword` **no persiste** al reiniciar — es intencional (ajustes rápidos).
- Solo `isPrimary` escribe `side.txt` para evitar race conditions en multi-monitor.
- Si `hyprctl` no está en el PATH del proceso qs, usar `/usr/bin/hyprctl`.
- El overlay corre en un proceso separado: NO usar singletons del main shell directamente.
- Si el main shell ya corre `hyprsunset`, puede haber conflicto en el toggle de luz azul — reportarlo.
