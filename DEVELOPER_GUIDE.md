# Quickshell — Guía de Desarrollo de Componentes Modulares

Este documento explica cómo estructurar e importar componentes en este repositorio, especialmente aquellos que se ejecutan como procesos independientes de Quickshell (`qs -p <ruta>.qml`), como el selector de fondos de pantalla, el selector de emojis o menús personalizados.

---

## 1. Arquitectura de Importación (Sin Enlaces Simbólicos)

Para evitar la fragilidad de los enlaces simbólicos (`ln -sf`), este proyecto utiliza una arquitectura de **Módulo Nominal de QML** llamado `quickshell`.

### 1.1 Configuración del Entorno (`QML_IMPORT_PATH`)
El motor de QML de Qt busca los módulos en las rutas especificadas por la variable de entorno `QML_IMPORT_PATH`. 
En este sistema, esta variable está configurada globalmente dentro del archivo de entorno de Hyprland (`~/.config/hypr/env.lua`):

```lua
hl.env("QML_IMPORT_PATH", os.getenv("HOME") .. "/.config")
```

Esto hace que la carpeta `~/.config/quickshell/` sea visible en QML como el módulo `quickshell`.

### 1.2 El Archivo `qmldir` Raíz
El archivo [qmldir](file:///home/tomas/.config/quickshell/qmldir) principal en la raíz registra todos los singletons y recursos globales bajo el módulo `quickshell`:

```qml
module quickshell
singleton Theme              1.0 Theme.qml
singleton I18n               1.0 Singletons/I18n.qml
singleton MediaColors        1.0 Singletons/MediaColors.qml
singleton MediaPrefs         1.0 Singletons/MediaPrefs.qml
WaveProgressBar             1.0 Services/WaveProgressBar.qml
...
```

---

## 2. Reglas para Nuevos Componentes e IA

Cuando vayas a crear un nuevo archivo `.qml` dentro de una subcarpeta (por ejemplo, `mi_nuevo_applet/`):

### ❌ REGLA 1: NO usar enlaces simbólicos (`ln -sf`)
Está prohibido crear enlaces simbólicos para `Theme.qml`, `I18n.qml` u otros archivos en las subcarpetas. El script de inicialización `setup.sh` no los generará y Git no debe trackearlos.

### ❌ REGLA 2: NO importar directorios padres relacionales (`import ".."`)
No utilices `import ".."` ni `import "../.."` para intentar acceder a los singletons. El motor de QML no resolverá los singletons registrados con versión (como `Theme` e `I18n`) si importas la carpeta como directorio plano.

###   REGLA 3: Usar la importación nominal (`import quickshell 1.0`)
Si tu nuevo componente necesita acceder a propiedades de estilo (`Theme`), traducciones (`I18n`), controles multimedia (`MediaPrefs`, `MediaColors`) o componentes globales (`WaveProgressBar`), **debes importar nominalmente el módulo raíz**:

```qml
import QtQuick
import Quickshell
import quickshell 1.0  // <--- IMPORTANTE: Hace visibles Theme, I18n, etc.

Item {
    width: 200
    height: 100

    Rectangle {
        anchors.fill: parent
        color: Theme.surface // Uso correcto de Theme
        
        Text {
            text: I18n.t("mi_modulo.saludo") // Uso correcto de I18n
            color: Theme.text
            font.family: Theme.fontFamily // Uso correcto de Theme.fontFamily
        }
    }
}
```

### ❌ REGLA 4: Usar fuentes del tema de forma explícita (`Theme.fontFamily`)
Todos los componentes de texto (`Text`, `TextInput`, `TextEdit`, `TextArea`, `Label`) deben tener asignada explícitamente una tipografía para evitar depender de las fuentes por defecto del sistema/Qt, facilitando cambios de fuente globales.
Debes usar uno de los tres aliases definidos en [Theme.qml](file:///home/tomas/.config/quickshell/Theme.qml):
* `Theme.fontFamily`: Para texto general, etiquetas, descripciones, formularios y cuerpo de texto.
* `Theme.fontFamilyDisplay`: Para títulos principales, encabezados de gran tamaño, relojes, fechas y elementos destacados (generalmente con tamaño >= 20px).
* `Theme.fontFamilyRounded`: Para botones, badges, indicadores, pestañas (tabs) y píldoras (pills).

**Ejemplo de uso correcto:**
```qml
Text {
    font.family: Theme.fontFamily
    text: "Mi texto general"
    color: Theme.text
}

Text {
    text: "12:00"
    font {
        family: Theme.fontFamilyDisplay
        pixelSize: 24
        bold: true
    }
}
```

### 🛈 REGLA 5: Sincronización del Efecto Blur (`MultiEffect`)
Para asegurar la coherencia estética en todo el escritorio y optimizar el rendimiento de la GPU (especialmente en modo juego), todos los componentes que usen desenfoques de fondo (`MultiEffect` o `ShaderEffectSource`) deben usar la propiedad unificada de `HyprlandConfig`:

* **`blurEnabled`**: Controla si el desenfoque está activo. Debe enlazarse a `HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive`.
* **`blurMax`**: Controla el radio máximo en píxeles. Debe enlazarse a `HyprlandConfig.quickshellBlurMax` (el cual adapta automáticamente el radio de Qt al algoritmo Kawase de Hyprland).

**Ejemplo de uso correcto:**
```qml
import quickshell 1.0 // <--- IMPORTANTE para acceder a HyprlandConfig y GamemodeService

ShaderEffectSource {
    id: blurBackground
    anchors.fill: parent
    // Desactivar renderizado/captura de texturas si el blur está inactivo o en modo juego
    live: !GamemodeService.gamemodeActive && HyprlandConfig.blurEnabled
    visible: !GamemodeService.gamemodeActive && HyprlandConfig.blurEnabled
    layer.enabled: !GamemodeService.gamemodeActive && HyprlandConfig.blurEnabled
    layer.smooth: true
    layer.effect: MultiEffect {
        blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
        blur: 1.0 // Fuerza de mezcla máxima (100% de blurMax)
        blurMax: HyprlandConfig.quickshellBlurMax // <--- Radio dinámico unificado
    }
}
```

### 🛈 REGLA 6: Campos de Texto Personalizados y Menú Contextual

Para mantener una coherencia visual y funcional en toda la interfaz de Quickshell, todos los campos de texto (`TextInput` y `TextEdit`) deben configurarse con las siguientes directrices de diseño y funcionalidad:

1. **Cursor y Selección Personalizados:**
   * `selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.3)`
   * `cursorDelegate: Component { Rectangle { width: 2.5; radius: 1.25; color: Theme.accent } }`

2. **Menú Contextual Customizado (Clic Derecho):**
   * Debe interceptarse el clic derecho (`Qt.RightButton`) mediante un `MouseArea` que capture el evento y posicione dinámicamente un `Popup` de menú contextual.
   * El menú debe incluir las acciones básicas: **Deshacer (Ctrl+Z)**, **Rehacer (Ctrl+Shift+Z)**, **Cortar (Ctrl+X)**, **Copiar (Ctrl+C)**, **Pegar (Ctrl+V)**, **Borrar (Supr)**, y **Seleccionar todo (Ctrl+A)**.
   * **Animación de Desplazamiento (Marquee):** Los textos de las opciones deben tener un contenedor con recorte (`clip: true`) y animación de desplazamiento lineal infinita (con un pause inicial de 1000ms) que se active al pasar el cursor (hover) si la etiqueta sobrepasa los límites del contenedor.
   * **Adaptabilidad de Opacidad y Sombra:** El fondo del menú contextual debe heredar dinámicamente la opacidad del fondo de la ventana que lo contiene (por ejemplo, `0.90` en `ConfigApp.qml` o `AppService.effectiveBgOpacity` en los lanzadores). Además, la sombra proyectada mediante `MultiEffect` debe habilitarse selectivamente (`shadowEnabled: AppService.effectiveBgOpacity > 0.49`) en función del espacio de nombres de la ventana (`qs-` vs `qsf-` de layer shell).

### ❌ REGLA 7: NO hardcodear rutas de usuario (`/home/tomas/`)
Está prohibido definir rutas absolutas del sistema de archivos en los scripts o archivos QML. Toda invocación a scripts helper (`python3`, etc.) o carga de recursos dinámicos debe calcularse dinámicamente:
* **Para scripts y configuración**: Usar `Quickshell.shellDir` mapeado a texto:
  ```qml
  // Ejecutar un script de forma portable
  command: ["python3", Quickshell.shellDir.toString().replace("file://", "") + "/scripts/mi-script.py"]
  ```
* **Para recursos estáticos (SVG, imágenes)**: Usar rutas relativas al archivo QML actual (ej. `../shortcuts_viewer/assets/win_logo.svg`).

### 🛈 REGLA 8: Optimización de Animaciones y Renderizado en Wayland
* **Evitar render-thread animators**: Nunca uses animadores del hilo de renderizado (`RotationAnimator`, `OpacityAnimator`, `ScaleAnimator`, etc.) para animaciones en bucle o cíclicas en Quickshell. En entornos layer-shell y Wayland personalizados, estos animadores saltan los controles de frame-throttling/VSync nativos de Qt Quick, provocando que la CPU/GPU suba al 100% y produzca ruido eléctrico (*coil whine*). Usa siempre animaciones estándar en el hilo principal (`NumberAnimation` sobre la propiedad `rotation`, `opacity`, etc.).
* **Canvas vs Repeaters para trazados dinámicos**: Si necesitas renderizar patrones repetitivos cambiantes (como bordes discontinuos, grillas o selecciones de recorte), evita usar `Repeater` con cientos de Rectangles individuales. Cada item y cada animación de escala/transición consume timers y ciclos de composición. Implementa un único componente **`Canvas`** y realiza el trazado de forma vectorial mediante `setLineDash()` en una sola llamada de dibujo (*single draw call*).

---

## 3. Estructuración de Subcarpetas Modulares

Si estás creando un nuevo módulo completo que requiera múltiples componentes internos:

1. **Crear la subcarpeta**: ej. `~/.config/quickshell/mi_modulo/`.
2. **Crear un `qmldir` local** (opcional): Solo si necesitás registrar componentes propios de esa subcarpeta para que sean visibles entre sí o exportables al shell principal.
3. **NO registrar duplicados en el `qmldir` local**: Nunca declares `singleton Theme 1.0 Theme.qml` ni similares en el `qmldir` de tu subcarpeta.
4. **Agregar imports**: En cada archivo `.qml` de tu carpeta que acceda a los singletons del sistema, recordá incluir `import quickshell 1.0` en la cabecera.

---

## 4. Comprobación y Testeo de Componentes Sueltos

Para testear un componente standalone de manera segura durante el desarrollo, ejecutalo indicando la ruta de importación en la terminal:

```bash
# Testear el componente en modo verbose
QML_IMPORT_PATH=~/.config qs -vv -p ~/.config/quickshell/mi_modulo/mi-script.qml
```
Si el componente arranca sin advertencias de `ReferenceError: Theme is not defined` o `I18n is not defined`, la estructura es 100% correcta.
