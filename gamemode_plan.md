# Plan de Implementación: Hyprland Gamemode / Performance Mode

Este plan describe la arquitectura y pasos necesarios para implementar un modo de rendimiento (gamemode) en Hyprland 0.55 Lua, controlado de forma sincronizada desde el menú de la overlay de juego (`SettingsMenu.qml`) y desde la app de configuración de energía (`EnergyManager.qml`), y activado automáticamente cuando se selecciona el perfil `powersave` en `CpuPowerService.qml`.

---

## 1. Arquitectura de Estado Sincronizado

Debido a que el menú de overlay y el shell principal corren en procesos de Quickshell independientes y no comparten variables en memoria (Singletons QML de procesos distintos), la comunicación del estado se realizará a través del sistema de archivos.

### Archivos de Estado (en `~/.cache/`)
- `~/.cache/hyprland-gamemode-manual`: Contiene `"true"` o `"false"`. Indica si el usuario activó manualmente el modo de rendimiento desde cualquier switch de la interfaz.
- `~/.cache/hyprland-gamemode`: Contiene `"true"` o `"false"`. Indica el estado activo consolidado que leerá Hyprland.

### Lógica de Consolidación
```
gamemodeActive = (CpuPowerService.currentGovernor == "powersave") || gamemodeManual
```
- Si el gobernador es `powersave`, el modo de rendimiento siempre estará **activo** (`true`) y los controles de interfaz estarán **deshabilitados** para evitar apagarlos manualmente.
- Si el gobernador no es `powersave`, el estado activo responderá directamente a la selección manual del usuario.

---

## 2. Componentes a Crear y Modificar

### A. Configuración de Hyprland 0.55 Lua

1. **Crear `/home/tomas/.config/hypr/gamemode.lua`**:
   Lee `~/.cache/hyprland-gamemode` y, si es `"true"`, anula la configuración base aplicando:
   - Apagar blur: `decoration.blur.enabled = false`
   - Apagar animaciones: `animations.enabled = false`
   - Quitar esquinas redondeadas: `decoration.rounding = 0`
   - Quitar sombras: `decoration.shadow.enabled = false`
   - Quitar gaps: `general.gaps_in = 0` y `general.gaps_out = 0`

2. **Modificar `/home/tomas/.config/hypr/hyprland.lua`**:
   Agregar `require("gamemode")` al final para que la configuración base se cargue primero y luego se sobrescriban las propiedades si el gamemode está activo.

### B. Servicio de Quickshell (Singleton)

3. **Crear `/home/tomas/.config/quickshell/Singletons/GamemodeService.qml`**:
   - Monitorea `CpuPowerService.currentGovernor`.
   - Lee y vigila `~/.cache/hyprland-gamemode-manual` usando `FileView` (sincronizando los dos procesos de Quickshell de inmediato).
   - Calcula `gamemodeActive` y `isLocked` (si está en powersave).
   - Escribe en `~/.cache/hyprland-gamemode` al cambiar `gamemodeActive` y ejecuta `hyprctl reload`.

### C. Interfaces de Usuario (Switches)

4. **Modificar `/home/tomas/.config/quickshell/game_overlay/SettingsMenu.qml`**:
   - Registrar `GamemodeService` en la lista de opciones.
   - Incrementar `toggleCount` a 5.
   - Agregar una fila de control (`SettingsRow`) en la interfaz:
     - Estado (`isOn`): `GamemodeService.gamemodeActive`
     - Habilitado: `!GamemodeService.isLocked`
     - Acción: alternar `GamemodeService.setGamemodeManual()`
   - Ajustar el índice de navegación por teclado.

5. **Modificar `/home/tomas/.config/quickshell/config/EnergyManager.qml`**:
   - Agregar una sección con un switch similar para controlar el modo de rendimiento.
   - Sincronizar el estado con `GamemodeService.gamemodeActive`.
   - Mostrarlo como activado y deshabilitado si `GamemodeService.isLocked` es `true`.

---

## 3. Plan de Pruebas

1. Cambiar el interruptor en el menú del juego (overlay) y verificar que se refleje en la aplicación de configuración de energía.
2. Comprobar que Hyprland apague instantáneamente animaciones, bordes redondeados y gaps.
3. Cambiar el gobernador a `powersave` desde la sección de energía, verificar que el switch de gamemode se bloquee en "activado" y deshabilitado en ambas interfaces.
4. Volver a cambiar el gobernador y comprobar que se restaure el estado anterior (manual).
