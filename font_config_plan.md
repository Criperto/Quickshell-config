# Plan de Diseño: Configuración de Fuentes (Quickshell & Sistema)

Este documento detalla el plan de diseño e implementación para agregar una opción de configuración de fuentes de texto dividida en dos categorías principales: **Quickshell** (fuentes internas de la barra y paneles) y **Sistema** (cambios en aplicaciones GTK 2/3/4, Qt 5/6, `gsettings` y el emulador de terminal Kitty).

---

## 1. Arquitectura General

```mermaid
graph TD
    A[FontManager.qml - UI] -->|Modifica valores| B[FontConfig.qml - Singleton]
    B -->|Reactivo en tiempo real| C[Theme.qml - Fuentes de Quickshell]
    B -->|Dispara al aplicar| D[apply-system-font.sh - Script]
    D -->|Actualiza| E[GTK 2/3/4 ~/.config/gtk-* & ~/.gtkrc-2.0]
    D -->|Actualiza| F[Qt 5/6 ~/.config/qt*ct/*.conf]
    D -->|Actualiza| G[GSettings org.gnome.desktop.interface]
    D -->|Actualiza| H[Kitty ~/.config/kitty/kitty.conf]
    B -->|Persistencia| I[config/font.conf]
```

La arquitectura se compone de:
1. **`Singletons/FontConfig.qml`**: Singleton registrado globalmente que almacena el esquema de configuración, las propiedades asociadas a las fuentes de Quickshell y del sistema, y maneja el proceso para aplicar los cambios en el sistema.
2. **`config/FontManager.qml`**: La interfaz visual de la Config App, dividida en dos pestañas (Quickshell y Sistema). Implementa un buscador/filtro interactivo que lista todas las fuentes disponibles mediante la API `Qt.fontFamilies()`, y un panel de previsualización dinámico.
3. **`scripts/apply-system-font.sh`**: Script en Bash que aplica las fuentes del sistema modificando archivos de configuración de GTK, Qt y Kitty, y ejecutando comandos de `gsettings`.
4. **`config/font.conf`**: Archivo de persistencia de configuración gestionado automáticamente por `ConfigBinder`.

---

## 2. Definición del Singleton (`FontConfig.qml`)

El singleton cargará y guardará las configuraciones en `config/font.conf`.

* **Propiedades de Quickshell**:
  * `fontFamily` (Default: `"Google Sans"`)
  * `fontFamilyDisplay` (Default: `"Google Sans Display"`)
  * `fontFamilyRounded` (Default: `"Google Sans"`)
* **Propiedades del Sistema**:
  * `systemFontFamily` (Default: `"Google Sans"`)
  * `systemFontSize` (Default: `10`)
  * `systemMonospaceFontFamily` (Default: `"Google Sans Code"`)
  * `systemMonospaceFontSize` (Default: `12`)

Se registrará en `qmldir` como:
```qml
singleton FontConfig 1.0 Singletons/FontConfig.qml
```

---

## 3. Script de Aplicación del Sistema (`apply-system-font.sh`)

Este script se ubicará en `scripts/apply-system-font.sh`. Su lógica modificará:

* **GTK 3/4 (`~/.config/gtk-3.0/settings.ini` y `~/.config/gtk-4.0/settings.ini`)**:
  ```ini
  gtk-font-name=NombreFuente Tamaño
  ```
* **GTK 2 (`~/.gtkrc-2.0`)**:
  ```ini
  gtk-font-name="NombreFuente Tamaño"
  ```
* **Qt 5 (`~/.config/qt5ct/qt5ct.conf`)**:
  Actualiza las claves `general` y `fixed` en la sección `[Fonts]` adaptadas al formato serializado de Qt 5:
  ```ini
  [Fonts]
  general="NombreFuente,Tamaño,-1,5,50,0,0,0,0,0,Regular"
  fixed="NombreFuenteMono,TamañoMono,-1,5,50,0,0,0,0,0,Regular"
  ```
* **Qt 6 (`~/.config/qt6ct/qt6ct.conf`)**:
  Similar a Qt 5, pero utilizando la serialización de Qt 6:
  ```ini
  [Fonts]
  general="NombreFuente,Tamaño,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,Regular,0,0"
  fixed="NombreFuenteMono,TamañoMono,-1,5,400,0,0,0,0,0,0,0,0,0,0,1,Regular,0,0"
  ```
* **GSettings (para compatibilidad general)**:
  ```bash
  gsettings set org.gnome.desktop.interface font-name 'NombreFuente Tamaño'
  gsettings set org.gnome.desktop.interface document-font-name 'NombreFuente Tamaño'
  gsettings set org.gnome.desktop.interface monospace-font-name 'NombreFuenteMono TamañoMono'
  ```
* **Kitty Terminal (`~/.config/kitty/kitty.conf`)**:
  ```bash
  sed -i "s|^font_family.*|font_family      NombreFuenteMono|" ~/.config/kitty/kitty.conf
  sed -i "s|^font_size.*|font_size        TamañoMono.0|" ~/.config/kitty/kitty.conf
  # Opcionalmente reestablece bold/italic a 'auto' para evitar problemas tipográficos
  sed -i "s|^bold_font.*|bold_font        auto|" ~/.config/kitty/kitty.conf
  sed -i "s|^italic_font.*|italic_font        auto|" ~/.config/kitty/kitty.conf
  sed -i "s|^bold_italic_font.*|bold_italic_font auto|" ~/.config/kitty/kitty.conf
  ```

---

## 4. Diseño Detallado de la Interfaz de Usuario (`FontManager.qml`)

El diseño visual heredará la estética premium del panel de Quickshell (colores HSL adaptativos, bordes redondeados y microinteracciones fluidas). Para maximizar el espacio de pantalla y la usabilidad, usaremos un **diseño basado en slots activos**:

```
+-----------------------------------------------------------------------------+
|  Fuentes                                                                    |
|  Personaliza las tipografías del shell y del sistema                        |
|                                                                             |
|  [ Pestaña: Quickshell ]                      [ Pestaña: Sistema ]          |
|  +---------------------------------------+  +-------------------------------+
|  | Slots de Fuente (Quickshell):         |  | Slots de Fuente (Sistema):    |
|  | [*] Principal    [*] Títulos   [*] Rd |  | [*] Sistema      [*] Monospace|
|  +---------------------------------------+  +-------------------------------+
|                                                                             |
|  +---------------------------+  +-------------------------------------------+
|  | Buscar fuente...   [ Lupa]|  | Vista Previa                              |
|  | +-----------------------+ |  |                                           |
|  | | Arial                 | |  | Familia: FONT FAMILY                      |
|  | | Google Sans           | |  |                                           |
|  | | JetBrains Mono        | |  | "El veloz murciélago hindú comía feliz..."|
|  | | Roboto                | |  | "The quick brown fox jumps over..."       |
|  | | ...                   | |  | "0123456789 ()[]{} +-*/="                 |
|  | +-----------------------+ |  |                                           |
|  +---------------------------+  +-------------------------------------------+
|                                                      [ Botón Aplicar (Syst) ]
+-----------------------------------------------------------------------------+
```

### 4.1 Slots de Selección Activos (State Machine)
En lugar de tener múltiples dropdowns grandes que ensucian la pantalla, la parte superior mostrará tarjetas horizontales (`RowLayout`) con los "slots" configurables.
* El usuario hace clic en una tarjeta para seleccionarla como el **Slot Activo**.
* La tarjeta seleccionada se destaca con un borde brillante (`Theme.accent`) y una opacidad superior.
* **Slots por Pestaña**:
  * **Pestaña 0 (Quickshell)**:
    * Slot 0: **Fuente Principal** (Modifica `FontConfig.fontFamily`).
    * Slot 1: **Títulos y Display** (Modifica `FontConfig.fontFamilyDisplay`).
    * Slot 2: **Componentes Redondeados** (Modifica `FontConfig.fontFamilyRounded`).
  * **Pestaña 1 (Sistema)**:
    * Slot 0: **General de Aplicaciones** (Modifica `FontConfig.systemFontFamily` y muestra control de tamaño `systemFontSize`).
    * Slot 1: **Terminal y Código (Mono)** (Modifica `FontConfig.systemMonospaceFontFamily` y muestra control de tamaño `systemMonospaceFontSize`).

### 4.2 Control de Búsqueda y Lista de Fuentes (Lado Izquierdo)
* **Campo de Búsqueda**:
  * Un contenedor redondeado (`radius: 10`) con un `TextInput` para filtrar la lista en tiempo real.
  * Muestra una pista ("Escribe para buscar fuente...") cuando está vacío.
* **Modelo Filtrado**:
  * Usaremos una propiedad calculada en JavaScript para el modelo del `ListView`:
    ```qml
    readonly property var allFonts: Qt.fontFamilies().sort()
    property string searchText: ""
    readonly property var filteredFonts: {
        if (searchText.trim() === "") return allFonts;
        return allFonts.filter(function(family) {
            return family.toLowerCase().indexOf(searchText.toLowerCase()) !== -1;
        });
    }
    ```
* **ListView Delegado**:
  * Cada elemento de la lista representa una familia tipográfica.
  * Muestra el nombre de la fuente renderizado con su propia familia tipográfica (`font.family: modelData`) para que el usuario previsualice el estilo en la lista.
  * Al hacer clic sobre una fuente en la lista, se actualiza el valor del **Slot Activo** actual.
  * Si es la pestaña **Quickshell**, el cambio se propaga y guarda inmediatamente. Si es **Sistema**, se actualiza una variable temporal y se activa el botón "Aplicar".

### 4.3 Panel de Vista Previa (Lado Derecho)
* Un gran rectángulo redondeado (`radius: 14`) con fondo ligeramente más claro (`Theme.surface` + offset de luminancia) que actúa como pizarra de previsualización.
* Muestra el nombre de la tipografía seleccionada y su estado (si está guardada, modificada sin aplicar, etc.).
* Despliega tres bloques de texto dinámicos:
  1. Alfabeto en español (acentos, Ñ) en caja alta y baja: *"El veloz murciélago hindú comía feliz cardo y trigo. La cigüeña tocaba el saxofón detrás del palenque de paja."*
  2. Oración en inglés estándar: *"The quick brown fox jumps over the lazy dog."*
  3. Números y caracteres especiales de código: *"0123456789 · () [] {} <> == != += -= -> =>"* (especialmente útil al previsualizar la fuente monoespaciada para terminal/programación).
* Todo el texto se renderiza reactivamente con la familia de fuentes actualmente seleccionada (y el tamaño correspondiente en el caso del sistema).

### 4.4 Controles de Tamaño (Tab de Sistema)
Cuando el usuario está en la pestaña de Sistema, la tarjeta de slot activo mostrará controles numéricos estilo **SpinBox** o botones incrementales `+` / `-` para cambiar el tamaño de fuente.
* Rangos válidos: de `6px` a `32px`.
* Incrementos de a `1px` mediante un temporizador `hold-repeat` idéntico al de `IconThemeManager.qml` para mayor comodidad.

### 4.5 Botonera de Acción
* Si se edita la pestaña **Sistema**, se despliega en la esquina inferior derecha un botón "Aplicar" con escala elástica (`Easing.OutCubic`) y cambio de color en hover.
* Al presionar "Aplicar", se inicia `FontConfig.applySystemSettings()`, activando un indicador spinner "Aplicando..." que deshabilita el botón temporalmente hasta que termine el script Bash en segundo plano.

---

---

## 5. Cambios en Archivos Existentes

### `Theme.qml`
Reemplazar las propiedades hardcodeadas por referencias a `FontConfig`:
```qml
    // ── Tipografía ────────────────────────────────────────────────────────────
    readonly property string fontFamily:        FontConfig.fontFamily
    readonly property string fontFamilyDisplay: FontConfig.fontFamilyDisplay
    readonly property string fontFamilyRounded: FontConfig.fontFamilyRounded
```

### `config/Singletons/ConfigRegistry.qml`
Agregar el módulo `fonts` en la categoría `"interface"`:
```qml
            }, {
                "id": "fonts",
                "title": I18n.t("config.modules.fonts"),
                "view": "FontManager",
                "icon": "type.svg"
            }, {
```

### `config/ConfigApp.qml`
Agregar el loader para `FontManager`:
```qml
                                    if (module.view === "IconThemeManager") return iconThemeMgrComp
                                    if (module.view === "FontManager")      return fontMgrComp
```
Y el componente asociado:
```qml
                Component {
                    id: fontMgrComp
                    FontManager {}
                }
```

### `languages/es/config.json`, `languages/en/config.json`, `languages/_template/config.json`
Agregar traducción para `"font"` y el módulo `"fonts"`.
Ejemplo (`es/config.json`):
```json
  "font": {
    "title": "Fuentes",
    "subtitle": "Personaliza las tipografías del shell y del sistema",
    "tab_quickshell": "Quickshell",
    "tab_system": "Sistema (Qt / GTK)",
    "search_font": "Buscar fuente...",
    "preview": "Previsualización",
    "applying": "Aplicando…",
    "apply": "Aplicar",
    "family": "Fuente principal",
    "family_display": "Fuente de títulos",
    "family_rounded": "Fuente redondeada",
    "system_family": "Fuente del sistema",
    "system_size": "Tamaño de fuente",
    "system_monospace": "Fuente monoespaciada",
    "system_monospace_size": "Tamaño de fuente mono",
    "config_header": "Fuentes — Configuración"
  },
  "modules": {
    ...
    "fonts": "Fuentes",
    ...
  }
```

---

## 6. Siguientes Pasos y Validación

Una vez implementados los archivos, se ejecutará:
1. `languages/check_translations.py` para asegurar que las nuevas claves están correctamente indexadas.
2. `qs-reload` o la ejecución de la Config App para probar la interfaz visual en tiempo real.
