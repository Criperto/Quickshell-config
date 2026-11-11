# Guía de Modificaciones para CripertoGTK y Scripts de Vista Previa

Este documento contiene las explicaciones detalladas y los fragmentos de código exactos necesarios para resolver los problemas de paridad visual, interactividad y bugs de layout en el tema **CripertoGTK** (para GTK3 y GTK4) y sus scripts de vista previa. 

---

## Índice de Modificaciones

1. **[GTK4 Preview Script]** Activar interactividad en el scrollbar horizontal (`gtk4_preview.py`).
2. **[GTK3 Theme]** Reducir el grosor visible del fondo (`trough`) del scrollbar.
3. **[GTK3 Theme]** Corregir la separación/gap entre la decoración y el contenido de la ventana.
4. **[GTK3 & GTK4 Themes]** Reducir el grosor del borde de ventana a la mitad (de 2px a 1px).
5. **[GTK4 Theme]** Añadir icono de flecha hacia abajo (Chevron) al ComboBox y rotación al abrirse.
6. **[GTK3 Theme]** Corregir el comportamiento del menú desplegable para que abra debajo del botón sin solaparlo.
7. **[GTK3 Theme]** Paridad de estilos y Chevron en el menú desplegable y menú de clic derecho.
8. **[GTK3 Theme]** Reducir el grosor físico del contenedor y fondo del scrollbar.
9. **[GTK3 Theme]** Paridad de color del deslizador (Scale Slider) usando color2 (`@success_color`).
10. **[GTK4 Theme]** Paridad del cursor de texto (Caret) en forma, grosor y soporte en el SpinBox.

---

## 1. Vista Previa GTK4: Scrollbar Horizontal Interactivo

### Archivo a modificar:
* `gtk4_preview.py` (Ubicado en el directorio de scratch o entorno del usuario).

### Razón del cambio:
En GTK4, los widgets no se expanden horizontalmente por defecto. Para que la barra de desplazamiento horizontal (`Gtk.Scrollbar`) tome el ancho de su contenedor y permita arrastrar su deslizador, se debe configurar explícitamente su propiedad `hexpand` en `True`.

### Código a aplicar:

```diff
         sb_h_label = Gtk.Label(label="H Scrollbar:")
         adj_h = Gtk.Adjustment(value=50, lower=0, upper=100, step_increment=1, page_increment=10, page_size=20)
         sb_h = Gtk.Scrollbar.new(Gtk.Orientation.HORIZONTAL, adj_h)
+        sb_h.set_hexpand(True)
         sb_h_box.append(sb_h_label)
         sb_h_box.append(sb_h)
         tab3_box.append(sb_h_box)
```

---

## 2. GTK3: Reducir Grosor de Fondo del Scrollbar (`trough`)

### Archivos a modificar:
* `gtk-3.0/gtk.css`
* `gtk-3.0/gtk-dark.css`

### Razón del cambio:
El deslizador del scrollbar (`slider`) tiene un borde transparente de `6px` con `background-clip: padding-box`, lo que hace que se vea muy fino. Sin embargo, el fondo (`trough`) ocupaba todo su tamaño asignado sin recortarse, lo que daba una sensación de desproporción. Aplicando un borde transparente de `6px` e idéntico `background-clip` al `trough`, su grosor visible coincide exactamente con el del deslizador.

### Código a aplicar (modificar la regla `scrollbar trough` cerca del final del archivo):

```diff
 scrollbar trough {
     background-color: rgba(255, 255, 255, 0.12);
-    border: none;
-    border-radius: 9999px;
-    margin: 6px;
+    border: 6px solid transparent;
+    border-radius: 9999px;
+    background-clip: padding-box;
+    margin: 0;
     padding: 0;
 }
```

---

## 3. GTK3: Corregir Separación / Gap de Decoración de Ventana

### Archivos a modificar:
* `gtk-3.0/gtk.css`
* `gtk-3.0/gtk-dark.css`

### Razón del cambio:
En decoraciones del lado del cliente (CSD), la falta de color de fondo en el contenedor `decoration` provoca que cualquier pequeña diferencia en las esquinas redondeadas entre el borde del contenedor (`14px`) y la ventana interna (`12px`) se dibuje transparente, mostrando el fondo de pantalla por detrás. Añadir `background-color: @theme_bg_color;` y ajustar el radio exterior a `13px` elimina completamente este espacio indeseado.

### Código a aplicar:

```diff
 decoration {
   transition: none;
   box-shadow: 0 3px 8px rgba(0, 0, 0, 0.2), 0 10px 18px rgba(0, 0, 0, 0.14), 0 8px 24px rgba(0, 0, 0, 0.12), 0 0 50px transparent;
-  border-radius: 14px;
-  border: 2px solid #dbdee5;
-  background-clip: border-box;
+  border-radius: 13px;
+  border: 1px solid #dbdee5;
+  background-clip: border-box;
+  background-color: @theme_bg_color;
   margin: 10px;
 }
 
 decoration:backdrop {
   transition: box-shadow 75ms cubic-bezier(0, 0, 0.2, 1);
   box-shadow: 0 1px 2px rgba(0, 0, 0, 0.2), 0 3px 4px rgba(0, 0, 0, 0.14), 0 1px 6px rgba(0, 0, 0, 0.12), 0 0 50px transparent;
-  border: 2px solid #dbdee5;
-  background-clip: border-box;
+  border: 1px solid #dbdee5;
+  background-clip: border-box;
+  background-color: @theme_bg_color;
 }
```

---

## 4. Reducir Grosor del Borde de Ventana a la Mitad (de 2px a 1px)

### Para GTK3 (`gtk-3.0/gtk.css` y `gtk-3.0/gtk-dark.css`):
Se resolvió modificando las líneas de `decoration` y `decoration:backdrop` mostradas en el punto anterior (`border: 2px solid ...` cambiado a `border: 1px solid ...`).

### Para GTK4 (`gtk-4.0/gtk.css` y `gtk-4.0/gtk-dark.css`):
En GTK4, el borde de la ventana se simula mediante una sombra (`box-shadow`) con radio de expansión de `2px` aplicado a `window.csd`. Se reduce a `1px`.

#### En `gtk-4.0/gtk.css` (Líneas de `window.csd` y `window.csd:backdrop`):
```diff
 window.csd {
   border-radius: 12px;
   transition: none;
   margin: 0;
   padding: 0;
-  box-shadow: 0 3px 8px rgba(0, 0, 0, 0.2), 0 10px 18px rgba(0, 0, 0, 0.14), 0 8px 24px rgba(0, 0, 0, 0.12), 0 0 0 2px #DC7600, 0 1px 2px transparent, 0 3px 4px transparent, 0 1px 6px transparent;
+  box-shadow: 0 3px 8px rgba(0, 0, 0, 0.2), 0 10px 18px rgba(0, 0, 0, 0.14), 0 8px 24px rgba(0, 0, 0, 0.12), 0 0 0 1px #DC7600, 0 1px 2px transparent, 0 3px 4px transparent, 0 1px 6px transparent;
 }
 
 window.csd:backdrop {
   transition: none;
-  box-shadow: 0 1px 2px rgba(0, 0, 0, 0.2), 0 3px 4px rgba(0, 0, 0, 0.14), 0 1px 6px rgba(0, 0, 0, 0.12), 0 0 0 2px #DC7600, 0 3px 8px transparent, 0 10px 18px transparent, 0 8px 24px transparent;
+  box-shadow: 0 1px 2px rgba(0, 0, 0, 0.2), 0 3px 4px rgba(0, 0, 0, 0.14), 0 1px 6px rgba(0, 0, 0, 0.12), 0 0 0 1px #DC7600, 0 3px 8px transparent, 0 10px 18px transparent, 0 8px 24px transparent;
 }
```

#### En `gtk-4.0/gtk-dark.css` (Líneas de `window.csd` y `window.csd:backdrop`):
```diff
 window.csd {
   border-radius: 12px;
   transition: none;
   margin: 0;
   padding: 0;
-  box-shadow: 0 3px 8px rgba(0, 0, 0, 0.2), 0 10px 18px rgba(0, 0, 0, 0.14), 0 8px 24px rgba(0, 0, 0, 0.12), 0 0 0 2px #dbdee5, 0 1px 2px transparent, 0 3px 4px transparent, 0 1px 6px transparent;
+  box-shadow: 0 3px 8px rgba(0, 0, 0, 0.2), 0 10px 18px rgba(0, 0, 0, 0.14), 0 8px 24px rgba(0, 0, 0, 0.12), 0 0 0 1px #dbdee5, 0 1px 2px transparent, 0 3px 4px transparent, 0 1px 6px transparent;
 }
 
 window.csd:backdrop {
   transition: none;
-  box-shadow: 0 1px 2px rgba(0, 0, 0, 0.2), 0 3px 4px rgba(0, 0, 0, 0.14), 0 1px 6px rgba(0, 0, 0, 0.12), 0 0 0 2px #dbdee5, 0 3px 8px transparent, 0 10px 18px transparent, 0 8px 24px transparent;
+  box-shadow: 0 1px 2px rgba(0, 0, 0, 0.2), 0 3px 4px rgba(0, 0, 0, 0.14), 0 1px 6px rgba(0, 0, 0, 0.12), 0 0 0 1px #dbdee5, 0 3px 8px transparent, 0 10px 18px transparent, 0 8px 24px transparent;
 }
```

---

## 5. GTK4: Flecha Chevron y Rotación en ComboBox

### Archivos a modificar:
* `gtk-4.0/gtk.css`
* `gtk-4.0/gtk-dark.css`
* Copiar el SVG a: `gtk-4.0/assets/scalable/chevron-down-symbolic.svg`

### Razón del cambio:
En sistemas sin ciertos paquetes de iconos instalados, `pan-down-symbolic` puede fallar al renderizar. Al enlazar directamente el archivo local `chevron-down-symbolic.svg` recoloreable mediante CSS, se asegura su correcta visualización. La rotación y animación suave se logran aprovechando el motor de transiciones CSS de GTK4 al comprobar si el botón de apertura del ComboBox está en estado `:checked` (activo).

### Código CSS a añadir (al final del archivo):

```css
/* Custom combobox dropdown chevron and transition */
combobox arrow,
dropdown arrow {
    -gtk-icon-source: -gtk-recolor(url("assets/scalable/chevron-down-symbolic.svg"));
    transition: transform 0.2s ease;
}

combobox button:checked arrow,
dropdown button:checked arrow,
combobox button:active arrow,
dropdown button:active arrow {
    transform: rotate(180deg);
}
```

---

## 6. GTK3: Menú Desplegable debajo del Botón (Sin Solapado)

### Archivos a modificar:
* `gtk-3.0/gtk.css`
* `gtk-3.0/gtk-dark.css`

### Razón del cambio:
Por comportamiento por defecto de GTK3, el menú de un `GtkComboBox` intenta abrirse centrando el elemento actualmente seleccionado sobre el botón del combo, tapándolo por completo. Para forzar un comportamiento moderno tipo lista desplegable (dropdown) que se abra siempre bajo el botón, se añade la propiedad de estilo `-GtkComboBox-appears-as-list: true;`.

### Código CSS a añadir:

```css
combobox {
    -GtkComboBox-appears-as-list: true;
}
```

---

## 7. GTK3: Paridad de Chevron y Estilos de Menú Desplegado

### Archivos a modificar:
* `gtk-3.0/gtk.css`
* `gtk-3.0/gtk-dark.css`
* Copiar el SVG a: `gtk-3.0/assets/scalable/chevron-down-symbolic.svg`

### Razón del cambio:
1. En GTK3, la flecha del ComboBox seguía usando el icono por defecto. Se añade la regla para cargar `chevron-down-symbolic.svg` y rotarla al estar abierto (`:checked` / `:active`).
2. Cuando el ComboBox usa `appears-as-list: true;`, su popup no es una ventana de clase `menu` normal, sino un `window.popup` con un listbox o treeview. Para corregir su estilo gris y plano y asimilarlo al menú de clic derecho, se añaden reglas de fondo, bordes, sombras e interactividad de fila.
3. El menú contextual de clic derecho con submenús también usaba la flecha por defecto. Se mapea el Chevron rotado `-90deg` (LTR, apuntando a la derecha) o `90deg` (RTL, apuntando a la izquierda).

### Código CSS a añadir (al final del archivo):

```css
/* Custom combobox dropdown chevron, transition, and hover menu styles */
combobox arrow {
    -gtk-icon-source: -gtk-recolor(url("assets/scalable/chevron-down-symbolic.svg"));
    transition: transform 0.2s ease;
}

combobox button:checked arrow,
combobox button:active arrow {
    transform: rotate(180deg);
}

/* Dropdown list/popup styles matching context menus */
window.popup,
window.popup menu,
window.popup treeview,
window.popup list,
window.popup scrolledwindow {
    background-color: @theme_bg_color;
    border-radius: 12px;
    border: none;
    box-shadow: 0 10px 30px rgba(0, 0, 0, 0.6);
}

window.popup treeview.view:hover,
window.popup list row:hover {
    background-color: alpha(@accent_color, 0.2);
}

window.popup treeview.view:selected,
window.popup list row:selected {
    background-color: @accent_color;
    color: white;
}

/* Submenu chevron arrow rotation in GTK3 context menu */
menu menuitem arrow:dir(ltr),
.menu menuitem arrow:dir(ltr),
.context-menu menuitem arrow:dir(ltr) {
    -gtk-icon-source: -gtk-recolor(url("assets/scalable/chevron-down-symbolic.svg"));
    -gtk-icon-transform: rotate(270deg);
}

menu menuitem arrow:dir(rtl),
.menu menuitem arrow:dir(rtl),
.context-menu menuitem arrow:dir(rtl) {
    -gtk-icon-source: -gtk-recolor(url("assets/scalable/chevron-down-symbolic.svg"));
    -gtk-icon-transform: rotate(90deg);
}
```

---

## 8. GTK3: Reducir Grosor Físico y Contenedor del Scrollbar

### Archivos a modificar:
* `gtk-3.0/gtk.css`
* `gtk-3.0/gtk-dark.css`

### Razón del cambio:
Aunque el `trough` tuviera bordes transparentes de `6px`, su contenedor de scrollbar padre seguía forzando un ancho/alto mínimo por defecto más grande, haciendo que el fondo gris siguiera viéndose muy grueso. Al limitar la altura de `scrollbar.horizontal` a `20px` (y su trough a `8px`) y el ancho de `scrollbar.vertical` a `20px` (y su trough a `8px`), logramos que el contenedor coincida exactamente con las dimensiones del deslizador.

### Código CSS a añadir (al final del archivo):

```css
/* Scrollbar dimensions fix to avoid thick trough */
scrollbar.horizontal {
    min-height: 20px;
}
scrollbar.horizontal trough {
    min-height: 8px;
}

scrollbar.vertical {
    min-width: 20px;
}
scrollbar.vertical trough {
    min-width: 8px;
}
```

---

## 9. GTK3: Cambiar Color del Deslizador (Scale Slider) a Color2

### Archivos a modificar:
* `gtk-3.0/gtk.css`
* `gtk-3.0/gtk-dark.css`

### Razón del cambio:
El control deslizante de volumen/brillo (Scale Slider) en GTK3 usaba color1 (`@accent_color`, magenta/rosa), mientras que en GTK4 usaba color2 (`@success_color`, cian/celeste). Modificamos la regla de override de la píldora para sincronizarlo.

### Código a aplicar (reemplazar la regla `scale slider` en los overrides del final):

```diff
 scale slider,
 scale slider:hover,
 scale slider:active {
-    background-color: @accent_color;
+    background-color: @success_color;
     border: none;
     box-shadow: none;
     transition: none;
 }
```

---

## 10. GTK4: Paridad de Grosor de Cursor de Texto (Caret) y Soporte en SpinBox

### Archivos a modificar:
* `gtk-4.0/gtk.css`
* `gtk-4.0/gtk-dark.css`

### Razón del cambio:
1. En GTK4, el cursor de texto de los cuadros de entrada (`entry` y `textview`) era extremadamente fino comparado al de GTK3 (que usa un aspecto de `0.11` haciendo que mida ~2px de ancho). Se configura `caret-width: 2px` para corregir sus dimensiones.
2. Adicionalmente, el spinbutton de GTK4 no heredaba el color personalizado del cursor de texto, por lo que agregamos la regla para aplicar el `caret-color` y `caret-width` a `spinbutton` y sus nodos de texto.

### Código CSS a añadir (al final del archivo):

```css
/* Text insertion cursor (caret) shape/dimensions and spinbutton parity */
entry,
textview text,
spinbutton text,
spinbutton {
    caret-color: @accent_color;
    caret-width: 2px;
}
```
