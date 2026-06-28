# Plan de Implementación: Visor Dinámico de Shortcuts (Quickshell QML)

Este documento detalla el diseño, la lógica de parseo y la interfaz de usuario para crear un visor dinámico de atajos de teclado (`shortcuts-viewer`). La aplicación se ejecutará de forma independiente (standalone) bajo Quickshell y analizará en tiempo real tus archivos de configuración.

Para facilitar la personalización futura a través de una interfaz gráfica (UI), separaremos limpiamente los atajos y comandos del **sistema/entorno** de las **aplicaciones genéricas**.

---

## 1. Estructura y Modularidad de Archivos

### A. Separación en Hyprland
1. **`system.lua` (NUEVO)**: Contiene los comandos, programas y keybinds del sistema. Esto incluye:
   * Llamadas IPC de Quickshell (`qs ipc call ...`).
   * Scripts del sistema (grabador de pantalla, capturas, bloqueo de pantalla, etc.).
   * Atajos esenciales de gestión de ventanas (focus, mover ventanas, cambiar de workspace, Alt+Tab, etc.).
   * El atajo global para abrir este visor de atajos de teclado.
   * *Propósito:* El usuario puede personalizar el atajo (teclas), pero el comando interno no es editable desde la UI de personalización común para no romper el sistema.
2. **[programs.lua](file:///home/tomas/.config/hypr/programs.lua)** y **[keybind.lua](file:///home/tomas/.config/hypr/keybind.lua)**: Contendrán **únicamente** aplicaciones genéricas de usuario (`zen-browser`, `kitty`, `pcmanfm-qt`, etc.) y sus atajos, donde tanto el atajo como el comando/aplicación son 100% personalizables.
3. **[hyprland.lua](file:///home/tomas/.config/hypr/hyprland.lua)**: Importará el nuevo módulo agregando `require("system")` en su secuencia de inicio.

### B. Distribución del Componente Shortcuts Viewer
```
📂 ~/.config/quickshell/
 └── 📂 shortcuts_viewer/
      ├── 📂 assets/
      │    ├── 📄 keycap_base.svg    (Base 9-slice para las teclas)
      │    └── 📄 win_logo.svg       (Icono de Super/Win opcional)
      ├── 📄 parse_shortcuts.py      (Parser de Lua a JSON - Lee 3 archivos)
      └── 📄 shortcuts-viewer.qml    (Interfaz de Quickshell con I18n)
```

---

## 2. Lógica del Parser (`parse_shortcuts.py`)

El parser en Python consolidará en tiempo real la información leyendo los tres archivos de Hyprland:
1. **[programs.lua](file:///home/tomas/.config/hypr/programs.lua)** (Apps genéricas)
2. **[keybind.lua](file:///home/tomas/.config/hypr/keybind.lua)** (Binds genéricos)
3. **`system.lua`** (Apps y Binds de sistema unificados)

### A. Extracción de Categorías Dinámicas e Internacionalización (I18n)
En lugar de escribir títulos literales en el código Lua, las categorías se definirán en los comentarios usando claves de traducción del catálogo global de idiomas (directorio `@[languages]`):

* Ejemplo de comentario en Lua:
  ```lua
  --Title: common.system
  ```
  O:
  ```lua
  --Title: config.workspaces
  ```

* **Procesamiento del Parser**:
  1. El parser escanea los archivos buscando comentarios que coincidan con `--Title: key.de.traduccion` o `-- Title: key.de.traduccion`.
  2. Asigna esa clave como el campo `"category"` para todos los atajos siguientes.
  3. Exporta la lista final en JSON con la clave de traducción cruda:
     ```json
     [
       {
         "keys": ["SUPER", "B"],
         "action": "Selector de fondos de pantalla",
         "command": "qs -p ...",
         "category": "common.system"
       }
     ]
     ```

* **Traducción en QML**:
  El componente de cabecera de la UI de Quickshell leerá el campo `"category"` y llamará dinámicamente al singleton global de traducción:
  ```qml
  Text {
      text: I18n.t(model.category) // Traduce "common.system" a "Sistema" en español, "System" en inglés, etc.
      color: Theme.accent
      font.bold: true
  }
  ```

---

## 3. Interfaz de Usuario en QML (`shortcuts-viewer.qml`)

### A. Estructura y Comportamiento de la Ventana
* **Tipo de Ventana**: `PanelWindow` de Quickshell con pantalla completa.
* **Capa Wayland**: `WlrLayershell.layer: WlrLayer.Overlay` y `WlrKeyboardFocus.Exclusive` para capturar teclado y ratón.
* **Fondo**: Un `Rectangle` negro translúcido (`color: "#d0000000"`) con **Blur** habilitado (aprovechando que su namespace `qs-shortcuts-viewer` coincide con la regla de desenfoque unificada de tu [windows.lua](file:///home/tomas/.config/hypr/windows.lua)).
* **Cierre Rápido**: Se cerrará al presionar `Escape` o al hacer click en el fondo oscuro (fuera de la tarjeta central).

### B. Tamaño Dinámico y Centrado (Inspirado en `Designs/kitchen-sink-v2.qml`)
Para adaptarnos a las dimensiones de cualquier monitor en el que se abra, la ventana flotante y su contenedor se calcularán dinámicamente basándose en la resolución de pantalla activa obtenida de `focusedMonitor` en Quickshell:

1. **Tamaño por Defecto**:
   * Ocupará la pantalla completa pero dejando un **10% de margen libre** en cada lado (es decir, el tamaño del visor será el **80% del ancho y alto del monitor activo**).
   * Fórmulas:
     * `width = focusedMonitor.width * 0.8`
     * `height = focusedMonitor.height * 0.8`
2. **Tamaño Mínimo**:
   * Permitirá reducir el tamaño de la ventana (para resoluciones pequeñas o redimensionado manual) pero aumentando el espacio libre en pantalla (dejando un mayor margen, ej: **40% de margen libre**, equivalente al **60% del tamaño del monitor**).
   * Fórmulas de Tamaño Mínimo:
     * `minimumWidth = focusedMonitor.width * 0.6`
     * `minimumHeight = focusedMonitor.height * 0.6`
3. **Centrado Dinámico**:
   * Implementará el despachador de centrado dinámico tras abrirse y detectar el foco:
     * `x = (focusedMonitor.width - width) / 2`
     * `y = (focusedMonitor.height - height) / 2`

### C. Elementos de la UI
1. **Buscador (Search Input)**:
   * Un campo de texto elegante arriba del todo.
   * Filtra dinámicamente la lista de atajos en tiempo real.
   * Autofoco al abrir la ventana.
2. **Listado de Atajos**:
   * Un `ListView` con scroll fluido (`Flickable`).
   * Los elementos se agrupan o separan visualmente por cabeceras basadas en las categorías dinámicas (`category`) leídas de los comentarios `--Title:`.
3. **Representación Visual de Teclas (Keycaps 3D)**:
   * Separa la combinación de teclas (ej: `["SUPER", "SHIFT", "S"]`) y las renderiza como una secuencia de teclas 3D estilizadas unidas por un signo `+`.

---

## 4. Diseño Dinámico de Teclas (Keycaps)

Para replicar con exactitud el aspecto 3D de las teclas físicas cargadas en tus capturas de pantalla, utilizaremos una técnica híbrida en QML combinando un archivo vectorial base SVG estructurado para **9-slice scaling** con contenedores dinámicos en QML.

### A. Gráfico Vectorial Base (`keycap_base.svg`)
Diseñaremos un único SVG base de tamaño fijo (ej: `120x96` px) estructurado de la siguiente manera:
1. **Capa 3D Inferior**: Un rectángulo con esquinas redondeadas anchas (`rx = 14`), relleno en gris medio-oscuro (`#A8A8A8`), desplazado verticalmente hacia abajo para dar efecto de profundidad.
2. **Capa Superior (Cuerpo)**: Un rectángulo superpuesto con el mismo redondeado (`rx = 14`), relleno en gris claro/aluminio (`#D6D6D6`).
3. **Placa Central Interna**: Un rectángulo concéntrico interior con esquinas redondeadas cerradas (`rx = 8`), relleno en carbón oscuro (`#1C1C1C`).

### B. Implementación Dinámica en QML (`Keycap.qml`)
Para evitar distorsiones al estirar la tecla para textos largos (ej. `SHIFT` vs `WIN`), usaremos el componente `BorderImage` de QML:

```qml
BorderImage {
    id: keycap
    source: "assets/keycap_base.svg"
    
    // Configura los márgenes de corte de 9-slice para mantener las curvas y la profundidad intactas
    border { left: 24; top: 24; right: 24; bottom: 32 }
    horizontalTileMode: BorderImage.Stretch
    verticalTileMode: BorderImage.Stretch

    // El ancho se calcula automáticamente según su contenido (texto o icono) más un padding
    width: Math.max(70, contentLayout.width + 36)
    height: 64 // Altura fija de la tecla

    RowLayout {
        id: contentLayout
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -4 // Compensa el efecto 3D empujando el texto ligeramente hacia arriba
        spacing: 6

        // 1. Soporte para icono vectorial opcional (Ej: Windows logo, Shift arrow)
        Image {
            id: keyIcon
            visible: source !== ""
            source: keycap.getIconForText(keyText.text) // Retorna la ruta al .svg del icono si existe
            sourceSize.width: 16
            sourceSize.height: 16
            fillMode: Image.PreserveAspectFit
        }

        // 2. Soporte para texto (Bold, adaptable)
        Text {
            id: keyText
            text: modelData // Ej: "WIN", "SHIFT", "A"
            font.bold: true
            font.pixelSize: 14
            color: "#FFFFFF"
            font.family: "monospace"
        }
    }
    
    // Mapeo automático de nombres a iconos SVG
    function getIconForText(txt) {
        var t = txt.toLowerCase();
        if (t === "super" || t === "win") return "assets/win_logo.svg";
        // if (t === "shift") return "assets/shift_arrow.svg";
        return "";
    }
}
```

Esta solución es extremadamente potente porque:
* El archivo SVG base nunca se distorsiona en sus esquinas ni en su relieve 3D.
* El ancho de la tecla se adapta de forma fluida a textos de cualquier longitud (como `CTRL`, `DELETE` o teclas de hardware largas).
* Soporta la anidación de pequeños archivos SVG para iconos (como el logo de Windows o flechas) manteniendo el texto visible y en negrita al lado del icono o sustituyéndolo.

---

## 5. Gestión de Instancia (Toggle)
Siguiendo las directrices de [STANDALONE_QML_GUIDE.md](file:///home/tomas/.config/quickshell/STANDALONE_QML_GUIDE.md), incluiremos el control de lockfile PID-aware:
* Si el visor ya está abierto, presionar la tecla rápida lo cerrará instantáneamente enviando un `SIGTERM` a la instancia existente.
* Si no está abierto, creará el lockfile y mostrará la ventana.

---

## 6. Mapeo en Hyprland

El atajo global para invocar este visor de atajos se ubicará en el nuevo archivo de sistema (`system.lua`), utilizando la combinación de teclas **`WIN + /`** (`SUPER + slash`):

```lua
hl.bind(mainMod .. " + slash", hl.dsp.exec_cmd("qs -p ~/.config/quickshell/shortcuts_viewer/shortcuts-viewer.qml"))
```
