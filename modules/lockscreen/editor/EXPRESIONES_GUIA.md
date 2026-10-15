# Guía y Catálogo del Motor de Expresiones Dinámicas (Lockscreen Expression Engine)

El Lockscreen de Quickshell cuenta con un **Motor de Expresiones Dinámicas** avanzado y reactivo. En lugar de asignar valores numéricos estáticos a los sliders del inspector o textos fijos en las etiquetas, puedes escribir fórmulas, funciones condicionales (`when`), transiciones interactivas (`toggle`, `cycle`), animaciones continuas (`spin`, `pulse`, `osc`, `wiggle`), transiciones de aparición única (`once`), curvas Bézier personalizadas, animaciones de color dinámicas, funciones matemáticas anidables (`map`, `clamp`, `lerp`), macros de sistema y comandos de consola en tiempo real.

---

## 1. Dónde y Cómo Usar las Expresiones

### En los Sliders del Inspector ([`KitchenSinkSlider.qml`](file:///home/tomas/.config/quickshell/modules/lockscreen/editor/controls/KitchenSinkSlider.qml))
1. Haz clic sobre el número de cualquier slider en el panel inspector (por ejemplo, **Escala Uniforme**, **Rotación**, **Posición**, **Opacidad**, **Barrido de Arco**, **Radio de Esquinas**).
2. Escribe directamente la fórmula o función (ej. `hover(1, 1.25)` o `spin(45)` o `when(hasCover, -32, -82, 350, "material")` o `+15`).
3. Presiona **Enter**:
   - Aparecerá un badge color acento `[fx]` junto al valor.
   - Si pasas el cursor sobre el badge `[fx]`, un tooltip mostrará la fórmula activa.
   - Si deseas volver a un valor estático, simplemente haz clic, escribe un número normal (ej. `45`), arrastra la barra del slider o pulsa el botón de reinicio.

### En los Campos de Color del Inspector ([`ColorExpressionInput.qml`](file:///home/tomas/.config/quickshell/modules/lockscreen/editor/controls/ColorExpressionInput.qml))
1. En las secciones **Color del Elemento** o **Color de Relleno / Borde** de las formas geométricas y textos, dispones de una caja de texto con muestra de color y badge `[fx]`.
2. Puedes ingresar:
   - Un color hex tradicional: `#ffffff`, `#ff4444`.
   - Una clave semántica del tema: `accent`, `text`, `color1`...`color15`, `surface`, `background`.
   - Una función de color dinámica: `hover(#ffffff, #ff4444)`, `toggle(accent, #ff0055)`, `when(isPlaying, accent, text, 300, "material")` o `pulse(color3, accent, 2.5)`.
3. Un botón `[X]` a la derecha permite borrar la expresión activa en cualquier momento y regresar a un color fijo.

### En la Regla de Visibilidad Condicional Universal ([`WidgetWrapper.qml`](file:///home/tomas/.config/quickshell/modules/lockscreen/widgets/WidgetWrapper.qml))
- Cualquier elemento dispone de la propiedad `visibleCondition` en su configuración / preset.
- Permite condicionar la visibilidad de cualquier widget a eventos del sistema (ej. `"hasCover"`, `"hasMedia"`, `"isPlaying"`, `"battery < 20"`, `"isCapsLock"`).
- Al alternar la visibilidad, se aplica un **desvanecimiento suave de 150ms** sin cortes abruptos.

### En los Campos de Texto ([`EditableClock.qml`](file:///home/tomas/.config/quickshell/modules/lockscreen/widgets/EditableClock.qml))
- En elementos de tipo texto libre (`custom_text`), puedes combinar texto normal con macros que empiezan con `$` o comandos de terminal entre `{}`.
- Ejemplo: `Kernel: {uname -r} • Usuario: $USER@$HOST • Batería: $BATTERY`.

---

## 2. Catálogo de Funciones para Sliders y Propiedades Numéricas

### A. Condicionales Dinámicos (`when` / `if`)

Permite alternar entre dos valores según una condición booleana del sistema en tiempo real. Soporta opcionalmente duración y curvas Bézier fluidas para alternancias suaves en runtime:

| Función | Parámetros | Ejemplo de Uso | Efecto |
| :--- | :--- | :--- | :--- |
| `when(condición, valTrue, valFalse, [duraciónMs=150], [easing="InOutQuad"])` | `condición`: expresión booleana<br>`valTrue`: valor si se cumple<br>`valFalse`: valor si no se cumple<br>`duraciónMs`: tiempo de transición<br>`easing`: tipo de curva o spline Bézier | `when(hasCover, -32, -82, 350, "material")` en Posición X<br>`when(isPlaying, 1.0, 0.4, 250, "OutCubic")` en Opacidad<br>`when(!hasCover, baseValue - 50, baseValue)` | Si hay carátula, se mantiene en `-32`; si no hay carátula, se desplaza suavemente a `-82` con curva Bézier Material Design. |

#### Variables y Operadores Soportados en la Condición:
- **Multimedia**: `hasMedia` (hay canción activa), `isPlaying` (reproduciendo audio), `hasCover` (canción cuenta con carátula de álbum).
- **Energía**: `isCharging` (cargador conectado), `hasBattery` (dispositivo con batería), `battery` (porcentaje 0–100, ej. `battery < 20`).
- **Seguridad y Teclado**: `isCapsLock` (Bloq Mayús activo), `isWrongPassword` (contraseña incorrecta).
- **Interacción**: `isHovered` (cursor sobre el widget), `isPressed` (clic activo).
- **Operadores**: `!`, `&&`, `||`, `==`, `!=`, `<`, `>`, `<=`, `>=`.

---

### B. Alternancia Interactiva por Clic (`toggle`, `cycle`, `stepToggle`)

Permite que cualquier elemento responda al hacer clic o tap sobre él para alternar estados:

| Función | Parámetros | Ejemplo de Uso | Efecto |
| :--- | :--- | :--- | :--- |
| `toggle(valA, valB, [duración=150], [easing])` | `valA`: estado 1<br>`valB`: estado 2<br>`duración`: ms<br>`easing`: curva | `toggle(1.0, 1.25, 200, "material")` en Escala<br>`toggle(0, 180, 300, "OutBack")` en Rotación | Con cada clic, alterna entre escala normal y 1.25x; o rota 180° con rebote elástico. |
| `cycle(v1, v2, v3, ...)` | Lista de valores escalares | `cycle(0, 90, 180, 270)` en Rotación<br>`cycle(1.0, 1.5, 0.8)` en Escala | Con cada clic sucesivo, avanza al siguiente valor de la lista en ciclo infinito. |
| `stepToggle(paso, [max=360])` | `paso`: incremento por clic<br>`max`: límite de reseteo | `stepToggle(45, 360)` en Rotación<br>`stepToggle(0.1, 2.0)` en Escala | Con cada clic incrementa 45° hasta alcanzar 360° y vuelve a 0°. |

---

### C. Animación Única de Aparición (`once` / `intro`)

> [!TIP]
> **Efecto Morphing Material You (PIN / Contraseña)**:
> Diseñada específicamente para dar vida a los glifos de contraseña cuando se escriben. Cada caracter nuevo ejecuta su animación de aparición independientemente (por ejemplo, nacer como un cuadrado recto y morphar suavemente a un círculo perfecto).

| Función | Parámetros | Ejemplo de Uso | Efecto |
| :--- | :--- | :--- | :--- |
| `once(desde, hasta, [duraciónMs=400], [delayMs=0], [easing=OutCubic])` | `desde`: valor inicial<br>`hasta`: valor final de reposo<br>`duraciónMs`: ms (def: 400)<br>`delayMs`: retraso en ms (def: 0)<br>`easing`: curva o Bézier | `once(0, 50, 450, 0, EaseInOut)` en Radio Unificado (`radiusUniform`)<br>`once(0.2, 1.0, 350, 0, OutBack)` en Escala Uniforme | Al aparecer el objeto, inicia con radio 0 (cuadrado) y se redondea fluidamente hasta 50 (círculo). O aparece con un ligero rebote elástico. |

---

### D. Interacción y Eventos de Mouse (`hover`, `press`)

Permiten que los elementos reaccionen fluidamente a la presencia del cursor o clics inmediatos:

| Función | Parámetros | Ejemplo de Uso | Efecto |
| :--- | :--- | :--- | :--- |
| `hover(normal, onHover, [duración=200], [easing])` | `normal`: valor en reposo<br>`onHover`: valor con cursor encima<br>`duración`: ms (def: 200)<br>`easing`: curva de animación | `hover(1.0, 1.2, 250, OutBack)` en Escala<br>`hover(0, -15, 200, bezier(0.4, 0, 0.2, 1))` en Posición Y | Crece suavemente con rebote elástico al pasar el mouse; o flota 15px hacia arriba con curva Bézier. |
| `press(normal, onPress, [duración=80])` o `press(onPress)` | `normal`: valor sin presionar<br>`onPress`: valor al clickear<br>`duración`: ms (def: 80) | `press(1.0, 0.88)` en Escala<br>`press(0.88)` | Feedback táctil que comprime el botón inmediatamente mientras se mantenga presionado. |

---

### E. Cinemática y Movimiento Continuo (Throttled & 0% CPU Coil Whine)

> [!IMPORTANT]
> **Rendimiento Garantizado**: Ninguna de estas funciones utiliza `RotationAnimator` ni hilos descontrolados. Todas corren con `NumberAnimation` estándar sincronizadas a los frames de Wayland y se **pausan automáticamente cuando Gamemode está activo**.

| Función | Parámetros | Ejemplo de Uso | Efecto |
| :--- | :--- | :--- | :--- |
| `spin(gradosPorSegundo)` | `gradosPorSegundo`: velocidad de giro | `spin(45)` en Rotación<br>`spin(-30)` | Giro continuo constante a 45 grados por segundo. |
| `add(paso, intervaloSegundos)` | `paso`: incremento de valor<br>`intervaloSegundos`: tiempo por paso | `add(6, 1)` en Rotación<br>`add(1, 0.5)` | Ticking exacto de segundero de reloj mecánico (avanza 6° cada 1 segundo). |
| `pulse(min, max, [periodo=2], [easing])` | `min`: valor valle<br>`max`: valor cresta<br>`periodo`: ciclo en seg | `pulse(0.95, 1.05, 3, EaseInOut)` en Escala<br>`pulse(0.5, 1.0, 2)` en Opacidad | Efecto de respiración suave y constante. |
| `osc(min, max, [periodo=3], [easing])` | `min`: límite mínimo<br>`max`: límite máximo<br>`periodo`: ciclo en seg | `osc(-15, 15, 3, OutQuad)` en Rotación | Péndulo armónico que oscila de un lado a otro. |
| `wiggle(frecuencia, amplitud)` | `frecuencia`: velocidad de vibración<br>`amplitud`: rango de variación | `wiggle(4.0, 10.0)` en Rotación<br>`wiggle(2.0, 8.0)` en Posición Y | Micro-vibración orgánica suave pseudo-aleatoria (flotación natural o temblor sutil). |
| `random(min, max, [intervaloSeg])` | `min`: límite mínimo<br>`max`: límite máximo<br>`intervaloSeg`: cadencia | `random(0.8, 1.2, 1.0)` en Escala<br>`random(-5, 5)` | Cambia aleatoriamente de valor cada intervalo de tiempo. |

---

### F. Funciones Matemáticas Anidables

Permiten realizar transformaciones y cálculos matemáticos dentro de cualquier propiedad o combinarse dentro de otras funciones como `when(...)`:

| Función | Parámetros | Ejemplo de Uso | Efecto |
| :--- | :--- | :--- | :--- |
| `clamp(val, min, max)` | Restringe `val` al rango `[min, max]` | `clamp(battery * 3.6, 0, 360)` | Limita el ángulo entre 0° y 360°. |
| `lerp(a, b, t)` | Interpolación lineal entre `a` y `b` con factor `t` (0.0 a 1.0) | `lerp(10, 100, 0.5)` ➔ `55` | Interpola suavemente dos magnitudes. |
| `map(val, inMin, inMax, outMin, outMax)` | Remapea `val` de un rango a otro | `map(battery, 0, 100, 20, 200)` en Ancho | Convierte el 0-100% de batería en un ancho de 20 a 200px. |
| `min(a, b)` / `max(a, b)` | Retorna el mínimo o máximo entre dos valores | `min(battery * 2, 100)` | Obtiene el extremo correspondiente. |
| `abs(val)` / `round(val)` | Valor absoluto o redondeo entero | `abs(-45)` ➔ `45`<br>`round(12.7)` ➔ `13` | Normaliza el signo o elimina decimales. |
| `sin(freq, [amp])` / `cos(freq, [amp])` | Seno y Coseno trigonométricos | `sin(3.1416 / 2, 50)` ➔ `50` | Cálculo de ondas y trayectorias circulares. |

---

### G. Sensores de Hardware y Variables de Contexto

| Variable / Función | Parámetros | Ejemplo de Uso | Efecto |
| :--- | :--- | :--- | :--- |
| `battery(min, max)` | `min`: valor con 0% batería<br>`max`: valor con 100% batería | `battery(0, 360)` en Barrido de Arco (`circleSweep`) | Convierte un círculo en un anillo medidor de batería estilo Apple Watch en tiempo real. |
| `audioVol(min, max)` | `min`: volumen 0%<br>`max`: volumen 100% | `audioVol(0, 360)` en Barrido | Medidor circular conectado al volumen maestro de audio. |
| `isAudioPlaying(onPlay, onPause)` | `onPlay`: valor si hay música<br>`onPause`: valor en pausa | `isAudioPlaying(spin(45), 0)` en Rotación<br>`isAudioPlaying(1.0, 0.0)` en Opacidad | El vinilo sólo gira si hay una canción sonando; o el widget se oculta si no hay música. |
| `baseValue` | Variable contextual | `when(!hasCover, baseValue - 50, baseValue)` | Hace referencia al valor original o de reposo del elemento antes de aplicar la expresión. |
| `timeSecond()` / `timeMinute()` / `timeHour()` | — | `rotation: timeSecond() * 6` | Permite construir manecillas de relojes analógicos funcionales usando formas simples. |

---

### H. Aritmética Rápida CAD (Estilo Blender / Figma)

Modifica el valor actual de forma relativa sin tener que recalcular mentalmente:

| Entrada | Valor Actual | Resultado |
| :--- | :--- | :--- |
| `+15` o `+=15` | `100` | `115` |
| `-20` o `-=20` | `100` | `80` |
| `*1.5` o `*=1.5` | `200` | `300` |
| `/2` o `/=2` | `400` | `200` |
| `50 + 25` | `—` | `75` |
| `-32 - 50` | `—` | `-82` (soporta números negativos y deltas) |

---

## 3. Curvas de Animación y Curvas Bézier Personalizadas

Cualquier función que acepte el parámetro `easing` (como `when`, `toggle`, `once`, `hover`, `press`, `pulse`, `osc`) soporta tanto nombres estándar como curvas Bézier cúbicas personalizadas:

### 1. Curvas de Material Design 3 / Android
- `material` / `standard`: Bézier Spline `[0.2, 0.0, 0.0, 1.0]` (Material Standard fluido).
- `decelerate` / `emphasized`: Bézier Spline `[0.0, 0.0, 0.2, 1.0]` (Entrada suave con desaceleración natural).
- `accelerate`: Bézier Spline `[0.4, 0.0, 1.0, 1.0]` (Salida acelerada rápida).

### 2. Nombres Estándar de Qt Quick
- `Linear`
- `EaseIn` / `InQuad`, `EaseOut` / `OutQuad`, `EaseInOut` / `InOutQuad`
- `InCubic`, `OutCubic`, `InOutCubic`
- `InBack`, `OutBack`, `InOutBack` (con efecto rebote elástico)
- `InBounce`, `OutBounce`, `InOutBounce`

### 3. Curvas Bézier Cúbicas Manuales (4 Coordenadas)
Puedes escribir tu propia curva de spline pasando 4 números:
- `bezier(x1, y1, x2, y2)` o `cubic-bezier(x1, y1, x2, y2)` o simplemente `"x1, y1, x2, y2"`.
- Ejemplos:
  - `when(hasCover, -32, -82, 350, "cubic-bezier(0.2, 0.0, 0.0, 1.0)")`
  - `hover(1.0, 1.35, 300, bezier(0.34, 1.56, 0.64, 1.0))` (Efecto elástico personalizado de Figma/CSS)
  - `once(0, 50, 450, 0, "0.0, 0.0, 0.2, 1.0")` (Morphing con desaceleración Material)

---

## 4. Expresiones Dinámicas para Colores

Disponibles para `textColor` (textos, relojes, iconos, botones de energía), `fillColor` (relleno de formas) y `strokeColor` (borde de formas):

| Función | Parámetros | Ejemplo de Uso | Efecto |
| :--- | :--- | :--- | :--- |
| `when(cond, colTrue, colFalse, [duración=150], [easing="InOutQuad"])` | Condición booleana y colores | `when(isPlaying, accent, text, 300, "material")`<br>`when(battery < 20, #ff3333, accent)` | Alterna reactivamente de color con transición suave según el estado del sistema. |
| `toggle(colA, colB, [duración=150], [easing])` | Colores en HEX (`#ffffff`), RGBA o nombres del tema (`accent`, `color3`, `text`, etc.) | `toggle(accent, #ff0055, 200, "material")` | Alterna entre dos colores con cada clic o tap. |
| `cycle(col1, col2, col3, ...)` | Lista de colores | `cycle(accent, #ff4444, #44ff88, #ffaa00)` | Itera por la paleta de colores con cada clic. |
| `hover(colorNormal, colorHover, [duración=200], [easing])` | Colores | `hover(#ffffff, #ff4444)`<br>`hover(text, accent, 250, OutBack)` | Cambia fluidamente de color al pasar el cursor por encima. |
| `press(colorNormal, colorPress, [duración=80])` o `press(colorPress)` | Colores | `press(#ffffff, #ff0055)`<br>`press(accent)` | Resalta de color de forma inmediata al clickear. |
| `once(colorInicio, colorFin, [duración=400], [delay=0], [easing])` | Colores | `once(#ff0055, #ffffff, 500, 0, EaseInOut)` | Transición de color al nacer o renderizarse el objeto. |
| `pulse(colorA, colorB, [periodo=2], [easing])` | Colores | `pulse(accent, color4, 2.5)` | Respiración cromática que transiciona suavemente entre dos tonos. |
| `battery(colorVacio, colorLleno)` | Colores | `battery(#ff3333, #33ff77)` | El color se interpola automáticamente según el nivel de batería (rojo en 0%, amarillo en 50%, verde en 100%). |
| `isAudioPlaying(colorPlay, colorPause)` | Colores | `isAudioPlaying(accent, text)` | Color acento si hay reproducción multimedia activa, o color texto si está en pausa. |

---

## 5. Composición Multi-Función y Expresiones Anidadas

Puedes combinar múltiples funciones dentro de un mismo slider o campo de color:

### 1. Expresiones Anidadas (Funciones dentro de Funciones)
```
when(hasMedia, map(battery, 0, 100, 10, 60), 0)
```
- Si hay música reproduciéndose, remapea el porcentaje de batería entre 10 y 60; si no hay música, vale 0.

### 2. Coma (`,`) para Estados Interactivos (Hover + Press)
```
hover(1.0, 1.18), press(0.88)
```
- **En reposo**: El elemento mide escala `1.0`.
- **Al pasar el cursor (Hover)**: Crece fluidamente a `1.18`.
- **Al hacer clic (Press)**: Se comprime inmediatamente a `0.88`.

```
hover(#ffffff, accent), press(#ff0055)
```
- En reposo es blanco, al pasar el cursor adquiere el color de acento, y al hacer clic brilla en magenta.

### 3. Suma (`+`) o Resta (`-`) para Cinemática Compuesta
```
spin(45) + osc(-15, 15, 3)
```
- El objeto gira continuamente a 45°/s mientras oscila pendularmente ±15°.

---

## 6. Macros y Comandos de Consola en Textos

En widgets de texto libre (`custom_text`):

### Macros de Sistema (prefijo `$`)
- `$USER`: Nombre del usuario actual (ej. `tomas`).
- `$HOST`: Hostname de la máquina (ej. `cachyos`).
- `$BATTERY`: Porcentaje de batería formateado (ej. `100%`).
- `$TRACK`: Nombre de la canción en reproducción en Spotify u otro reproductor MPRIS.
- `$ARTIST`: Nombre del artista actual.
- `$WEATHER_TEMP`: Temperatura actual reportada por el servicio de clima.
- `$DATE`: Fecha actual del sistema.

### Ejecución de Comandos de Terminal (`{comando}`)
Puedes escribir cualquier comando de consola entre llaves `{}`:

- `"Kernel: {uname -r}"` ➔ `Kernel: 6.13.0-cachyos`
- `"Uptime: {uptime -p}"` ➔ `Uptime: up 2 hours, 15 minutes`
- `"GPU: {nvidia-smi --query-gpu=name --format=csv,noheader}"`
- `"Paquetes: {pacman -Q | wc -l}"`

> [!CAUTION]
> **Seguridad Estricta**: Comandos que requieran elevación de privilegios (`sudo`, `doas`, `pkexec`, `su`) están **estrictamente bloqueados**.
> Si se escribe `{sudo pacman -Syu}`, el sistema **no ejecutará el comando** y mostrará de inmediato:
> `[No permitido: sudo no soportado]`
