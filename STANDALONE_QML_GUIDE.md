# Guía de Desarrollo para Componentes QML Standalone (Independientes)

Esta guía documenta la estructura, estándares y buenas prácticas para crear archivos `.qml` nuevos en este repositorio que se ejecutan como procesos independientes de Quickshell (utilizando `qs -p /ruta/al/componente.qml` o `quickshell -p ...`). Ejemplos existentes incluyen el selector de emojis (`emoji-picker.qml`), el selector de fondos de pantalla (`wallpaper-picker.qml`) y el lanzador personalizado (`custom-launcher.qml`).

---

## 1. Reglas Críticas de Arquitectura e Imports

Para garantizar que el componente standalone herede correctamente el sistema de temas (`Theme.qml`) y el sistema de traducciones (`I18n.qml`) sin romper el proyecto, **debes seguir estas directrices**:

### ❌ NO usar enlaces simbólicos (`ln -sf`)
Está terminantemente prohibido duplicar o enlazar físicamente archivos como `Theme.qml` o `I18n.qml` en la subcarpeta del nuevo componente.

### ❌ NO usar imports relativos padres (`import ".."`)
No intentes importar directorios padres mediante rutas relativas. QML no puede resolver e instanciar los singletons versionados si no se importan nominalmente a través del módulo.

### ✔️ Usar la importación nominal (`import quickshell 1.0`)
El motor de QML de este sistema está configurado para buscar el módulo nominal `quickshell` en la ruta `~/.config/` (gracias a la variable de entorno `QML_IMPORT_PATH` definida en Hyprland). 

Cualquier componente standalone debe estructurar sus imports de la siguiente manera:
```qml
import "."
import quickshell 1.0  // <--- IMPORTANTE: Hace visibles Theme, I18n, etc.
import QtQuick
import Quickshell
```

---

## 2. Gestión de Instancia Única (Lockfile y Toggle PID-Aware)

Cuando ejecutas un menú, selector o launcher desde un atajo de teclado, es muy probable que presionar el atajo nuevamente deba realizar una de estas acciones:
1. **Cerrar** el proceso existente si ya está abierto (efecto *Toggle*).
2. **Re-enfocar** o mover la ventana al espacio de trabajo activo si está en otro monitor.
3. **Ignorar** y prevenir ejecuciones duplicadas en segundo plano.

Para lograr esto de forma robusta y evitar *locks persistentes* rotos tras un cuelgue, se utiliza un script PID-aware en bash ejecutado por un componente `Process` de Quickshell.

### Estructura de LockCheck
El script realiza lo siguiente:
- Lee el archivo de bloqueo (lockfile) en `/dev/shm` o `$XDG_RUNTIME_DIR`.
- Si el archivo existe, lee el PID y verifica si el proceso está vivo y corresponde a nuestro widget (buscando el nombre del widget en `/proc/$PID/cmdline`).
- Si ya existe, finaliza la instancia anterior (`SIGTERM`) o toma foco, y luego sale (`Qt.quit()`).
- Si no existe (o el PID guardado pertenece a un proceso muerto), escribe el PID del proceso actual (`$PPID`) en el lockfile y continúa la inicialización.

---

## 3. Plantilla Base (Boilerplate)

Aquí tienes una plantilla base que implementa de forma nativa:
- Resolución de variables globales de entorno.
- Sistema de bloqueo por lockfile PID-aware.
- Limpieza automática del lockfile al destruir o cerrar la ventana.
- Integración directa con `Theme` e `I18n`.

Crea tu componente copiando el siguiente bloque:

```qml
import "."
import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: root

    // ── 1. Configuración de Archivos y Título ──────────────────────────────
    readonly property string widgetName: "mi-nuevo-widget" // <--- Cambiar por el nombre único de tu widget
    readonly property string windowTitle: "qs-" + widgetName

    readonly property string lockFile: {
        var runtimeDir = Quickshell.env("XDG_RUNTIME_DIR");
        if (runtimeDir) return runtimeDir + "/qs-" + widgetName + ".lock";
        var user = Quickshell.env("USER") || "user";
        return "/dev/shm/qs-" + widgetName + "-" + user + ".lock";
    }

    // ── 2. Control de Instancia Única (Lockfile PID-aware) ─────────────────
    Process {
        id: lockCheck
        command: ["/bin/sh", "-c",
            "L='" + root.lockFile + "'; " +
            "if [ -f \"$L\" ] && PID=$(cat \"$L\" 2>/dev/null) && [ -n \"$PID\" ] " +
            "&& kill -0 \"$PID\" 2>/dev/null && grep -q '" + root.widgetName + "' \"/proc/$PID/cmdline\" 2>/dev/null; then " +
            "  echo exists; " +
            "else " +
            "  echo \"$PPID\" > \"$L\"; echo new; " +
            "fi"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                var t = line.trim();
                if (t === "exists") {
                    Qt.quit(); // Ya hay una instancia ejecutándose, nos cerramos
                } else if (t === "new") {
                    win.visible = true; // Instancia única, mostramos la ventana
                }
            }
        }
    }

    // Proceso encargado de limpiar el lockfile al cerrar el widget
    Process {
        id: lockRemove
        command: ["/bin/sh", "-c", "rm -f '" + root.lockFile + "'"]
        running: false
        onRunningChanged: if (!running) Qt.quit()
    }

    Component.onDestruction: {
        // Asegurar la remoción física del lockfile si el motor QML se apaga
        lockRemove.running = true;
    }

    > [!IMPORTANT]
    > **Ciclo de vida del proceso en destrucción:**
    > QML destruye los objetos de forma asíncrona. Si tu widget standalone utiliza un `Process` persistente para monitorizar o bloquear archivos (como el lockfile), asegúrate de que el comando de remoción se ejecute de forma síncrona en el manejador `Component.onDestruction`, o vincula su detención al estado del componente raíz para evitar la fuga de procesos huérfanos.

    // ── 3. Definición de la Ventana (Elige una opción) ──────────────────────

    // OPCIÓN A: PanelWindow (Para interfaces de pantalla completa, overlays o barras)
    PanelWindow {
        id: win
        title: root.windowTitle
        visible: false // Controlado por lockCheck

        // Configuración de Layer Shell (Wayland)
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        WlrLayershell.namespace: root.windowTitle
        exclusionMode: ExclusionMode.Ignore

        // Contenido
        Rectangle {
            anchors.fill: parent
            color: Theme.surface // Uso correcto del Theme del sistema
            
            Text {
                anchors.centerIn: parent
                text: I18n.t("app.title") // Uso del traductor global
                color: Theme.text
            }

            // Acciones para cerrar limpiamente
            Keys.onEscapePressed: root.lockRemove.running = true
        }
    }

    /*
    // OPCIÓN B: FloatingWindow (Para popups de tamaño fijo o flotantes típicos de XDG)
    FloatingWindow {
        id: win
        title: root.windowTitle
        width: 400
        height: 300
        visible: false // Controlado por lockCheck
        color: "transparent"

        Rectangle {
            anchors.fill: parent
            radius: 8
            color: Theme.surface
            border.color: Theme.border
            border.width: 1

            Text {
                anchors.centerIn: parent
                text: "Ventana Flotante Standalone"
                color: Theme.text
            }

            Keys.onEscapePressed: root.lockRemove.running = true
        }
    }
    */
}
```

---

## 4. Ejecución, Testeo y Depuración

### Comando de Prueba Rápida
Dado que la variable de entorno `QML_IMPORT_PATH` debe apuntar a la carpeta superior de `quickshell` (que es `~/.config`), debes especificarla al probar manualmente si tu entorno de terminal no la ha cargado todavía:

```bash
QML_IMPORT_PATH=~/.config qs -vv -p ~/.config/quickshell/mi_nuevo_widget/mi-script.qml
```

> [!TIP]
> El flag `-vv` habilita la depuración en modo verbose. Presta atención a la consola para descartar errores de importación de módulos o propiedades no resueltas.

### Integración con Hyprland
Para mapear tu nuevo script standalone a un atajo de teclado en `hyprland`, agrégalo a tu archivo de configuración de atajos usando la ruta absoluta.

> [!TIP]
> **Portabilidad en atajos de Hyprland:**
> Para evitar declarar la variable de entorno `QML_IMPORT_PATH=~/.config` en cada atajo de teclado individual de tu gestor de ventanas, asegúrate de que la variable esté declarada globalmente en tu script de arranque o en [env.lua](file:///home/tomas/.config/hypr/env.lua):
> ```lua
> hl.env("QML_IMPORT_PATH", os.getenv("HOME") .. "/.config")
> ```
> De esta forma, el atajo en Hyprland se simplifica a la ejecución directa, garantizando la portabilidad en cualquier máquina:
> ```ini
> bind = $mainMod, X, exec, qs -p ~/.config/quickshell/mi_nuevo_widget/mi-script.qml
> ```
