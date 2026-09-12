# Scrollbar del Sidebar — ConfigApp.qml

> Historial de cambios y contexto de la sesión de refactoring visual del sidebar de la Config App.
> Fecha: 2026-07-27

---

## Objetivo

Mover la barra de desplazamiento vertical del sidebar (lista de categorías/módulos de configuración) 
desde la derecha del panel hacia la **izquierda**, para que no quede visualmente en el medio de la 
pantalla entre el sidebar y el panel de contenido.

---

## Lo que NO funcionó

### Intento 1: `anchors.left` en `ScrollBar.vertical`

```qml
ScrollBar.vertical: ScrollBar {
    policy: ScrollBar.AsNeeded
    anchors.left: parent.left
    anchors.right: undefined
    contentItem: Rectangle { ... }
}
```

**Resultado:** La lógica interna C++ de Qt Quick Controls 2 fuerza la posición horizontal del 
`ScrollBar.vertical` a la derecha del `Flickable` (`x = flickable.width - scrollbar.width`), 
ignorando los `anchors` declarados en QML.

---

### Intento 2: `Binding on x { value: 0 }` en `ScrollBar.vertical`

```qml
ScrollBar.vertical: ScrollBar {
    x: 0
    Binding on x { value: 0 }
    ...
}
```

**Resultado:** El binding en `x` también es sobreescrito por el motor interno de Qt Quick Controls. 
La barra sigue en la derecha.

---

## Solución definitiva

El problema de raíz es que `ScrollBar.vertical` es una **propiedad adjunta** (attached property) 
de `Flickable`, y Qt Quick Controls administra la geometría del control internamente en C++, 
ignorando cualquier sobreescritura de posición desde QML.

### Enfoque correcto: ScrollBar independiente

La solución es:
1. Envolver el `Flickable` en un `Item` contenedor.
2. **NO** usar `ScrollBar.vertical` (la propiedad adjunta).
3. Declarar un `ScrollBar` como hijo directo del `Item` contenedor, anclado manualmente a la izquierda.
4. Vincular manualmente `size` y `position` del `ScrollBar` a la `visibleArea` del `Flickable`.
5. Manejar el scroll en `onPositionChanged` actualizando `catFlickable.contentY`.

```qml
// ── Lista de categorías ──────────────────
Item {
    Layout.fillWidth: true
    Layout.fillHeight: true

    Flickable {
        id: catFlickable
        anchors.fill: parent
        anchors.leftMargin: 12   // ← espacio para no solapar con el scrollbar
        contentHeight: catColumn.implicitHeight
        flickableDirection: Flickable.VerticalFlick
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        // ... contenido (highlight, catColumn, etc.) ...
    }

    // ScrollBar independiente, anclado al borde IZQUIERDO del Item contenedor
    ScrollBar {
        id: sidebarScrollBar
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        z: 10
        policy: ScrollBar.AsNeeded
        visible: size < 1.0
        active: catFlickable.moving || catFlickable.flicking
        orientation: Qt.Vertical

        size: catFlickable.visibleArea.heightRatio
        position: catFlickable.visibleArea.yPosition

        onPositionChanged: {
            if (pressed) {
                catFlickable.contentY = position * catFlickable.contentHeight
            }
        }

        contentItem: Rectangle {
            implicitWidth: 4; radius: 2
            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
        }
    }
}
```

---

## Ajuste final: separación visual

Tras colocar el scrollbar a la izquierda, los elementos de la lista quedaban pegados a él. 
Se resolvió con `anchors.leftMargin: 12` en el `Flickable`:

```qml
Flickable {
    id: catFlickable
    anchors.fill: parent
    anchors.leftMargin: 12   // ← 12px de separación entre scrollbar y elementos
    ...
}
```

---

## Resumen de cambios en ConfigApp.qml

| Qué                          | Antes                              | Después                                      |
|------------------------------|------------------------------------|----------------------------------------------|
| Tipo de ScrollBar            | `ScrollBar.vertical` (adjunto)     | `ScrollBar` standalone hijo de `Item`        |
| Posición                     | Derecha (forzado por Qt)           | Izquierda (`anchors.left: parent.left`)       |
| Separación con los elementos | Sin margen                         | `anchors.leftMargin: 12` en el `Flickable`   |
| Control del scroll           | Automático vía propiedad adjunta   | Manual via `visibleArea` + `onPositionChanged`|

---

## Principio clave (para reutilizar)

> **En Qt Quick Controls 2, `ScrollBar.vertical` / `ScrollBar.horizontal` son propiedades adjuntas 
> gestionadas internamente en C++. Su posición NO puede ser sobreescrita desde QML con `anchors`, 
> `x`/`y`, ni `Binding on x`. Para posicionar el scrollbar libremente, declararlo como componente 
> `ScrollBar` standalone e independiente del Flickable, vinculando `size`/`position` manualmente.**
