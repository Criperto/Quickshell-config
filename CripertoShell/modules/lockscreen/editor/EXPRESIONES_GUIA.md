# Guía y Catálogo del Motor de Expresiones Dinámicas (Lockscreen Expression Engine V2)

El Lockscreen de Quickshell cuenta con un **Motor de Expresiones Dinámicas V2** basado en un parser Pratt recursivo determinista, reactivo y seguro. En lugar de asignar valores estáticos a los sliders del inspector o textos fijos en las etiquetas, puedes escribir fórmulas matemáticas, funciones condicionales (`when`), operadores de comparación y ternarios (`? :`), física de resortes con amortiguación real (`anim`, `spring`, `follow`), transiciones de aparición única (`once`), curvas Bézier cúbicas, interpolación cromática (`mix`), cinemáticas continuas puras (`spin`, `pulse`, `osc`, `wiggle`), lectura reactiva entre elementos (`prop`), macros del sistema y ejecución controlada de comandos en tiempo real.

---

## 1. Dónde y Cómo Usar las Expresiones

### En los Sliders del Inspector ([`KitchenSinkSlider.qml`](controls/KitchenSinkSlider.qml))
1. Haz clic sobre el número de cualquier slider en el panel inspector (por ejemplo, **Escala Uniforme**, **Rotación**, **Posición**, **Opacidad**, **Dimensiones**, **Barrido de Arco**, **Radio de Esquinas**).
2. Escribe directamente la fórmula o función (ej. `lerp(56, 176, anim(expanded, spring(10, 0.65, 1, 0.5)))` o `spin(45)` o `when(hasCover, -32, -82, 350, "material")` o `+15`).
3. Presiona **Enter**:
   - Aparecerá un badge color acento `[fx]` junto al valor.
   - Si pasas el cursor sobre el badge `[fx]`, un tooltip mostrará la fórmula activa.
   - Si deseas volver a un valor estático, simplemente haz clic, escribe un número normal (ej. `45`), arrastra la barra del slider o pulsa el botón de reinicio.

### En los Campos de Color del Inspector ([`ColorExpressionInput.qml`](controls/ColorExpressionInput.qml))
1. En las secciones **Color del Elemento** o **Color de Relleno / Borde** de las figuras geométricas y textos, dispones de una caja de texto con muestra de color y badge `[fx]`.
2. Puedes ingresar:
   - Un color hex tradicional: `#ffffff`, `#ff4444`.
   - Una clave semántica del tema: `accent`, `text`, `surface`, `background`, `border`, `muted`, `color1`...`color15`.
   - Una función de color dinámica: `hover(#ffffff, #ff4444)`, `toggle(accent, #ff0055)`, `when(isPlaying, accent, text, 300, "material")`, `mix(accent, text, anim(expanded, spring))` o `pulse(color3, accent, 2.5)`.
3. Un botón `[X]` a la derecha permite borrar la expresión activa en cualquier momento y regresar a un color fijo.

### En la Regla de Visibilidad Condicional Universal ([`WidgetWrapper.qml`](../widgets/WidgetWrapper.qml))
- Cualquier elemento dispone de la propiedad `visibleCondition` en su configuración / preset.
- Permite condicionar la visibilidad de cualquier widget a eventos o variables de estado (ej. `"hasCover"`, `"hasMedia"`, `"hasMedia && expanded"`, `"battery < 20"`, `"isCapsLock"`).
- Al alternar la visibilidad, se aplica un **desvanecimiento suave configurable** (`fadeInMs`, `fadeOutMs`, `fadeDelayMs`) sin cortes abruptos.

### En Áreas Interactivas y Hitbox ([`WidgetWrapper.qml`](../widgets/WidgetWrapper.qml))
- Cualquier elemento puede definir una sección `hitbox` y un diccionario de `actions` para responder a clics del usuario:
  - `actions.onTap: "flip(expanded)"` conmuta la variable de estado `expanded` entre 0 y 1.
  - `actions.onTapOutside: "set(expanded, 0)"` colapsa el elemento al hacer clic en cualquier otra parte de la pantalla.
  - `hitbox.consume: true` previene que el clic traspase hacia widgets situados por debajo.

### En los Campos de Texto ([`EditableClock.qml`](../widgets/EditableClock.qml))
- En elementos de tipo texto libre (`custom_text`), puedes combinar texto normal con macros que empiezan con `$` o comandos de consola entre `{}`.
- Ejemplo: `Kernel: {uname -r} • Usuario: $USER@$HOST • Batería: $BATTERY`.

---

## 2. Operadores y Precedencia de Evaluación

El motor V2 incorpora un parser Pratt completo que respeta la precedencia algebraica estándar, permitiendo expresiones matemáticas complejas con paréntesis y comparaciones encadenadas sin depender de `eval()` ni `new Function()`.

### Tabla de Operadores (en orden decreciente de precedencia)

| Nivel | Operadores | Tipo | Asociatividad | Ejemplo | Resultado |
| :---: | :--- | :--- | :---: | :--- | :--- |
| **1** | `()` | Agrupación | — | `(2 + 3) * 4` | `20` |
| **2** | `!`, `+` unario, `-` unario | Unarios | Derecha | `-32 - 50`, `!hasCover` | `-82`, booleano |
| **3** | `*`, `/`, `%` | Multiplicativos | Izquierda | `2 + 3 * 4`, `mod(17, 5)` | `14`, `2` |
| **4** | `+`, `-` | Aditivos | Izquierda | `50 + 25 - 10` | `65` |
| **5** | `<`, `<=`, `>`, `>=` | Relacionales | Izquierda | `battery >= 50` | `true` si battery ≥ 50 |
| **6** | `==`, `!=` | Igualdad | Izquierda | `hour == 12` | booleano |
| **7** | `&&` | Conjunción lógica | Izquierda | `hasMedia && isPlaying` | booleano |
| **8** | `\|\|` | Disyunción lógica | Izquierda | `!hasBattery \|\| isCharging` | booleano |
| **9** | `? :` | Operador ternario | Derecha | `hasCover ? -32 : -82` | `-32` o `-82` |

> [!NOTE]
> La notación científica está completamente soportada (ej. `1e-3` evalúa a `0.001`).

---

## 3. Variables de Contexto y Hardware

El singleton unificado `LockEnv` inyecta automáticamente variables reactivas del entorno Wayland, MPRIS, batería y sensores:

| Variable | Tipo | Descripción / Rango | Ejemplo de Uso |
| :--- | :---: | :--- | :--- |
| `hasMedia` | boolean | Hay reproductor MPRIS activo con metadatos válidos | `hasMedia && expanded` |
| `isPlaying` | boolean | El reproductor está actualmente en reproducción | `isPlaying ? 1.0 : 0.4` |
| `hasCover` | boolean | La pista en reproducción cuenta con carátula de álbum | `when(hasCover, -32, -82)` |
| `mediaProgress` | real | Progreso de la pista actual normalizado de `0.0` a `1.0` | `300 * mediaProgress` |
| `mediaPosition` | real | Posición actual de reproducción en segundos | `mediaPosition > 30` |
| `mediaLength` | real | Duración total de la pista actual en segundos | `mediaPosition / mediaLength` |
| `isShuffle` | boolean | Modo aleatorio activo en el reproductor | `isShuffle ? accent : text` |
| `isLoop` | boolean | Modo de repetición activo (bucle de lista o pista) | `isLoop ? accent : text` |
| `canNext` / `canPrev` | boolean | El reproductor soporta avanzar o retroceder de pista | `canNext && !isShuffle` |
| `battery` | real | Nivel de carga de batería (0 a 100) | `clamp(battery * 3.6, 0, 360)` |
| `hasBattery` | boolean | El equipo dispone de batería | `!hasBattery \|\| isCharging` |
| `isCharging` | boolean | Cargador de energía conectado | `isCharging ? 1.0 : 0.7` |
| `volume` | real | Nivel del volumen maestro del sistema (0.0 a 1.0) | `lerp(0, 100, volume)` |
| `isCapsLock` | boolean | Tecla Bloq Mayús (Caps Lock) activa | `isCapsLock ? #ffaa00 : text` |
| `isWrongPassword` | boolean | Estado de fallo de autenticación de contraseña | `isWrongPassword ? 1.0 : 0.0` |
| `screenW` / `screenH` | real | Ancho y alto en píxeles de la pantalla actual | `screenW / 2` |
| `t` | real | Reloj global en segundos continuos (`LockClock.t`) | `sin(t * 2, 20)` |
| `hour` / `minute` / `second` | int | Hora (0–23), minuto (0–59) y segundo actual (0–59) | `hour >= 6 && hour < 22` |
| `isHovered` | boolean | El cursor se encuentra posicionado sobre el elemento | `isHovered ? 1.2 : 1.0` |
| `isPressed` | boolean | El botón del ratón está presionado sobre el elemento | `isPressed ? 0.9 : 1.0` |
| `baseValue` | real | Valor numérico original de reposo del elemento | `baseValue + 15` |

---

## 4. Estado Reactivo (`state`, Scopes y Sincronización)

El motor Lockscreen V2 cuenta con un almacén reactivo centralizado (`LockStateStore`). Los estados permiten crear componentes interactivos complejos como paneles desplegables, pestañas, acordeones y mini-reproductores.

### Declaración de Estado
El estado se declara como un diccionario de pares clave-valor dentro de la raíz del preset o dentro de un grupo:
```json
{
  "id": "group_musica",
  "type": "group",
  "alias": "musica",
  "state": {
    "expanded": 0,
    "tabIndex": 1
  }
}
```

### Lectura y Resolución de Scopes
1. **Identificador Directo**: Escribir `expanded` en cualquier expresión dentro del grupo (o en hijos del grupo) resuelve directamente al valor de la variable en el scope local.
2. **Función Explícita**: `state('expanded')` consulta explícitamente el estado.
3. **Jerarquía de Búsqueda**: El motor busca el identificador primero en el grupo local (`scopeId`), luego en el scope raíz (`@`), y finalmente en los builtins del sistema.
4. **Ciclo de Vida Limpio**: En cada bloqueo de pantalla (`LockContext.onReady`), se ejecuta `LockStateStore.reset()`, garantizando que todos los estados retornen a sus valores declarados por defecto.

---

## 5. Física de Resortes (Spring), `anim(...)`, `follow(...)` y `mix(...)`

Para evitar animaciones lineales artificiales, el motor incluye simulación física de resortes amortiguados de segundo orden:

$$\ddot{x} + 2\zeta\omega\dot{x} + \omega^2 x = 0$$

### Función `anim(variable, [motion])`
Convierte un cambio discreto de estado (por ejemplo `expanded = 0` o `expanded = 1`) en un valor suave y continuo entre `0.0` y `1.0`:
```
lerp(56, 176, anim(expanded, spring(10, 0.65, 1, 0.5)))
```

### Sintaxis de `spring(...)`
```
spring(tension, damping, mass, [epsilon])
```
- `tension`: Rigidez del resorte (velocidad de respuesta, por defecto `10.0`).
- `damping`: Coeficiente de amortiguación (por defecto `0.65`; valores < 1.0 rebotan ligeramente; 1.0 es críticamente amortiguado).
- `mass`: Masa inercial del objeto (por defecto `1.0`).
- `epsilon`: Umbral de parada en reposo (determinado automáticamente por `PropertyMeta` según el tipo de propiedad si se omite).

### Presets de Spring
| Preset | Tensión | Amortiguación | Masa | Sensación Visual |
| :--- | :---: | :---: | :---: | :--- |
| `springsoft` | 8.0 | 0.75 | 1.0 | Suave, flotante y elegante |
| `spring` | 10.0 | 0.65 | 1.0 | Estándar Material You, respuesta ágil |
| `springsnappy` | 14.0 | 0.60 | 1.0 | Rápido, elástico y preciso |
| `springbouncy` | 10.0 | 0.50 | 1.0 | Rebote pronunciado y dinámico |

> [!NOTE]
> En resortes físicos, el parámetro de duración se omite o ignora: el tiempo exacto de transición lo determinan la física de masa y amortiguación.

### Función `follow(expresión, [motion])`
Se utiliza como token raíz en una propiedad para hacer que el valor siga dinámicamente cualquier expresión reactiva aplicando física amortiguada continua:
```
follow(when(hasCover, -32, -82), springsnappy)
```

### Función `mix(colorA, colorB, t)`
Interpola en el espacio cromático entre dos colores utilizando un factor normalizado `t` (0.0 a 1.0):
```
mix(text, accent, anim(expanded, spring))
```

---

## 6. Catálogo de Funciones Numéricas y Matemáticas

### A. Condicionales Dinámicos (`when` / `if`)
Alterna entre dos valores según una condición en tiempo real:
```
when(condición, valTrue, valFalse, [duraciónMs=150], [easing="InOutQuad"])
```
> [!IMPORTANT]
> Cuando `when()` se usa anidada dentro de otra función matemática (ej. `lerp(when(...), ...)`), evalúa de forma instantánea. Para obtener interpolaciones suaves y fluidas con cambios de estado, utiliza `anim(variable, spring)` dentro de `lerp()`.

### B. Funciones Matemáticas Puras
Todas las funciones son completamente anidables dentro de cualquier propiedad:

| Función | Parámetros | Ejemplo de Uso | Efecto |
| :--- | :--- | :--- | :--- |
| `clamp(val, min, max)` | Acota `val` al rango `[min, max]` | `clamp(battery * 3.6, 0, 360)` | Limita el ángulo entre 0° y 360°. |
| `lerp(a, b, t)` | Interpolación lineal entre `a` y `b` con factor `t` | `lerp(10, 100, 0.5)` ➔ `55` | Interpola magnitudes escalares. |
| `map(val, inMin, inMax, outMin, outMax)` | Remapea un valor entre dos intervalos | `map(battery, 0, 100, 20, 200)` | Convierte 0-100% de batería en ancho de 20 a 200px. |
| `step(edge, x)` | Retorna `0` si `x < edge`, sino `1` | `step(50, battery)` | Función escalón unitario. |
| `smoothstep(edge0, edge1, x)` | Interpolación Hermite suave entre 0 y 1 | `smoothstep(0, 10, 5)` ➔ `0.5` | Suavizado en forma de S sin discontinuidades. |
| `mod(x, y)` | Módulo o residuo de la división | `mod(second, 10)` | Ciclos periódicos enteros. |
| `pow(base, exp)` | Potenciación | `pow(2, 4)` ➔ `16` | Curvas de crecimiento no lineal. |
| `sqrt(x)` | Raíz cuadrada | `sqrt(64)` ➔ `8` | Cálculos de distancias euclidianas. |
| `floor(x)` / `ceil(x)` | Redondeo entero inferior o superior | `floor(7.9)` ➔ `7`, `ceil(7.1)` ➔ `8` | Truncamiento y pasos discretos. |
| `round(x)` / `abs(x)` | Redondeo cercano o valor absoluto | `round(12.7)` ➔ `13`, `abs(-45)` ➔ `45` | Normalización numérica. |
| `sign(x)` | Retorna el signo (`-1`, `0`, `1`) | `sign(-15)` ➔ `-1` | Sentido direccional. |
| `min(a, b)` / `max(a, b)` | Extremo menor o mayor | `min(battery * 2, 100)` | Límite superior o inferior. |
| `sin(freq, [amp])` / `cos(freq, [amp])` | Seno y coseno trigonométricos | `cos(0, 50)` ➔ `50` | Movimiento armónico circular. |
| `ease(curve, t)` | Curva de aceleración matemática (0 a 1) | `ease("inQuad", 0.5)` ➔ `0.25` | Evaluación directa de curvas de aceleración. |
| `prop(alias, nombreProp)` | Lectura reactiva de otro elemento | `prop("player_bg", "width")` | Vinculación y layout dinámico entre widgets. |

### C. Cinemática Continua y Reloj Analógico (0% CPU Coil Whine, Throttled por Wayland)
Todas las cinemáticas continuas se calculan analíticamente a partir de `LockClock.t` o `TimeProvider` y se pausan automáticamente si `GamemodeService` está activo:

| Función | Parámetros | Ejemplo de Uso | Efecto |
| :--- | :--- | :--- | :--- |
| `timeSecond([smooth])` | `smooth=true` para barrido continuo | `timeSecond(true)` en Rotación | Gira 360° en 60 segundos (segundero). |
| `timeMinute([smooth])` | `smooth=true` para barrido continuo | `timeMinute(true)` en Rotación | Gira 360° en 60 minutos (minutero). |
| `timeHour([smooth])` | `smooth=true` para barrido continuo | `timeHour(true)` en Rotación | Gira 360° en 12 horas / 30° por hora (horario 12h). |
| `timeHour24([smooth])` | `smooth=true` para barrido continuo | `timeHour24(true)` en Rotación | Gira 360° en 24 horas / 15° por hora (horario 24h). |
| `spin(gradosPorSegundo)` | Velocidad de giro en grados/s | `spin(45)` en Rotación | Giro continuo suave a 45°/s. |
| `pulse(min, max, [periodo=2], [easing])` | Límites y periodo en segundos | `pulse(0.95, 1.05, 3)` en Escala | Efecto continuo de respiración. |
| `osc(min, max, [periodo=3], [easing])` | Límites y periodo en segundos | `osc(-15, 15, 3)` en Rotación | Oscilación armónica de péndulo. |
| `wiggle(frecuencia, amplitud)` | Frecuencia y amplitud | `wiggle(4.0, 10.0)` en Rotación | Micro-vibración orgánica suave. |
| `add(paso, intervaloSegundos)` | Incremento por segundo | `add(6, 1)` en Rotación | Segundero discreto de reloj mecánico. |
| `random(min, max, [intervaloSeg])` | Rango y cadencia | `random(0.8, 1.2, 1.0)` | Cambio aleatorio con cadencia periódica. |

> [!TIP]
> **Adición vs Absoluto**:
> - En propiedades de ángulo (`rotation`) y desplazamiento (`groupOffsetX`, `groupOffsetY`, `posX`, `posY`), las cinemáticas continuas (`spin`, `osc`, `wiggle`) **suman su valor a la posición base del elemento**, permitiendo componer movimientos sin desplazar el origen.
> - En propiedades de escala (`scaleX`, `uniformScale`) y opacidad (`elementOpacity`), devuelven valores absolutos normalizados.

### D. Interacción y Clic Directo (Tokens Raíz)
| Función | Parámetros | Ejemplo | Efecto |
| :--- | :--- | :--- | :--- |
| `hover(normal, onHover, [duración=200], [easing])` | Reposo y valor con cursor encima | `hover(1.0, 1.2, 250, OutBack)` | Escala reactiva al pasar el puntero. |
| `press(normal, onPress, [duración=80])` | Reposo y valor al pulsar el ratón | `press(1.0, 0.88)` | Compresión táctil al clickear. |
| `toggle(valA, valB, [duración=150], [easing])` | Dos valores de alternancia | `toggle(0, 180, 300, OutBack)` | Conmuta entre dos estados por clic. |
| `cycle(v1, v2, v3, ...)` | Lista finita de valores | `cycle(0, 90, 180, 270)` | Avanza cíclicamente con cada clic. |
| `stepToggle(paso, [max=360])` | Incremento por clic y límite | `stepToggle(45, 360)` | Incrementa escalonadamente por clic. |
| `once(desde, hasta, [duración=400], [delay=0], [easing])` | Valor inicial y de reposo | `once(0, 50, 450, 0, EaseInOut)` | Morphing de aparición única (útil para glifos). |

> [!NOTE]
> **Regla de Token Único**: Cada propiedad admite como máximo un token raíz de cada tipo (por ejemplo, un solo `hover`, un solo `press`, un solo `follow`).

---

## 7. Hitbox, Acciones Interactivas y Fundido Configurable

Los elementos pueden recibir interacción del usuario mediante la clave `hitbox` y ejecutar acciones mediante `actions`:

```json
"hitbox": {
  "enabled": true,
  "mode": "rect",
  "cursor": "pointer",
  "consume": true,
  "enabledWhen": "hasMedia"
},
"actions": {
  "onTap": "flip(expanded)",
  "onTapOutside": "set(expanded, 0)",
  "onHoverExit": "delay(5000, set(expanded, 0))",
  "onHoverEnter": "cancel()"
}
```

### Propiedades de `hitbox`
- `enabled`: Habilita o deshabilita el área interactiva.
- `mode`: Forma del puntero y detección (`"rect"` o `"circle"`).
- `cursor`: Icono del cursor en Wayland (`"pointer"`, `"default"`).
- `consume`: Si es `true`, el evento de clic no se propaga a los elementos situados debajo.
- `enabledWhen`: Condición booleana evaluada en runtime para habilitar el hitbox (ej. `"hasMedia"`).

### Eventos Soportados en `actions`
- `onTap`: Se ejecuta al hacer clic sobre el hitbox.
- `onTapOutside`: Se ejecuta al hacer clic en cualquier punto de la pantalla fuera del hitbox.
- `onHoverEnter`: Se ejecuta cuando el cursor ingresa al área del hitbox.
- `onHoverExit`: Se ejecuta cuando el cursor sale del área del hitbox.

### Lista Cerrada de Acciones
| Acción | Sintaxis | Descripción |
| :--- | :--- | :--- |
| `set` | `set(variable, valor)` | Asigna un valor numérico o booleano a una variable de estado. |
| `flip` | `flip(variable)` | Conmuta booleanamente entre `0` y `1`. |
| `inc` | `inc(variable, [delta=1])` | Incrementa o decrementa la variable. |
| `cyclestate` | `cyclestate(variable, v1, v2, ...)` | Avanza la variable al siguiente valor de la lista. |
| `reset` | `reset([scope])` | Restaura las variables de estado a sus valores iniciales. |
| `delay` | `delay(ms, acción)` | Programa la ejecución de una acción tras `ms` milisegundos. |
| `cancel` | `cancel()` | Cancela cualquier temporizador programado por `delay()`. |
| `media` | `media("play_pause" \| "next" \| "prev" \| "shuffle" \| "loop")` | Ejecuta un comando en el reproductor MPRIS activo. |
| `fire` | `fire(alias, "onTap")` | Despacha un evento a otro elemento por su `alias` único. |

### Fundido Suave Configurable (Fade)
- `fadeInMs`: Duración en milisegundos de la animación de aparición (por defecto 150 ms).
- `fadeOutMs`: Duración de la animación de desaparición (por defecto 150 ms).
- `fadeDelayMs`: Retardo antes de iniciar la aparición (ideal para crear efectos escalonados / staggered entre elementos de un grupo).

---

## 8. Curvas de Animación y Bézier Cúbicas

Cualquier función que acepte el parámetro `easing` soporta:
1. **Material Design 3**: `material` / `standard` (`[0.2, 0.0, 0.0, 1.0]`), `decelerate` / `emphasized` (`[0.0, 0.0, 0.2, 1.0]`), `accelerate` (`[0.4, 0.0, 1.0, 1.0]`).
2. **Estándar Qt / Penner**: `linear`, `inQuad`, `outQuad`, `inOutQuad`, `inCubic`, `outCubic`, `inOutCubic`, `inBack`, `outBack`, `inBounce`, `outBounce`.
3. **Curvas Bézier Manuales**: Pasando las 4 coordenadas como string o llamada: `"0.2, 0.0, 0.0, 1.0"` o `bezier(0.34, 1.56, 0.64, 1.0)`.

---

## 9. Macros y Comandos de Consola en Textos

En widgets de texto (`custom_text`), se pueden intercalar macros del sistema y comandos controlados:

### Macros del Sistema (prefijo `$`)
- `$USER`: Nombre del usuario actual.
- `$HOST`: Hostname de la máquina.
- `$BATTERY`: Porcentaje de batería con formato (ej. `85%`).
- `$TRACK`: Título de la pista MPRIS actual.
- `$ARTIST`: Artista de la pista actual.
- `$WEATHER_TEMP`: Temperatura actual.
- `$DATE`: Fecha actual formateada.

### Comandos de Terminal (`{comando}`)
Ejecución de binarios directos sin invocación de shell (sin subshell `/bin/sh`), con whitelist estricta:
- `Kernel: {uname -r}` ➔ `Kernel: 6.13.0-cachyos`
- `Uptime: {uptime -p}` ➔ `Uptime: up 2 hours, 15 minutes`
- `Memoria: {free -h}`
- `Espacio: {df -h /}`
- `Sensores: {sensors}`
- `CPU: {cat /proc/loadavg}`

> [!CAUTION]
> **Seguridad Estricta**:
> 1. Están prohibidos pipes (`|`), puntos y comas (`;`), operadores lógicos (`&&`, `||`), backticks (`` ` ``), sustituciones (`$()`), y redirecciones (`>`, `<`).
> 2. Comandos que intenten elevación de privilegios (`sudo`, `doas`, `pkexec`, `su`) son rechazados de inmediato.
> 3. La lectura con `cat` sólo se permite en rutas de sistema autorizadas (`/sys/...`, `/proc/...`).

---

## 10. Ejemplo Completo: Mini-Reproductor Expandible (`por_defecto_2.json`)

El preset `por_defecto_2.json` implementa un mini-reproductor interactivo completo combinando todos los componentes del motor V2:

1. **Estado en el Grupo**:
   ```json
   "id": "group_1790273313628",
   "alias": "musica",
   "state": { "expanded": 0 }
   ```
2. **Hitbox y Acciones en el Fondo**:
   ```json
   "id": "shape_media_bg_1790273313628",
   "alias": "player_bg",
   "hitbox": { "enabled": true, "mode": "rect", "cursor": "pointer", "consume": true, "enabledWhen": "hasMedia" },
   "actions": {
     "onTap": "flip(expanded)",
     "onTapOutside": "set(expanded, 0)",
     "onHoverExit": "delay(5000, set(expanded, 0))",
     "onHoverEnter": "cancel()"
   },
   "expressions": {
     "width": "lerp(402, 440, anim(expanded, spring(10, 0.65, 1, 0.5)))",
     "height": "lerp(56, 176, anim(expanded, spring(10, 0.65, 1, 0.5)))",
     "groupOffsetY": "lerp(0, -60, anim(expanded, spring(10, 0.65, 1, 0.5)))",
     "radiusUniform": "lerp(20, 28, anim(expanded, spring(10, 0.65, 1, 0.5)))"
   }
   ```
3. **Movimiento Sincronizado de la Portada**:
   ```json
   "expressions": {
     "groupOffsetX": "lerp(-171, -158, anim(expanded, spring(10, 0.65, 1, 0.5)))",
     "groupOffsetY": "lerp(0, -86, anim(expanded, spring(10, 0.65, 1, 0.5)))",
     "width": "lerp(40, 96, anim(expanded, spring(10, 0.65, 1, 0.5)))",
     "height": "lerp(40, 96, anim(expanded, spring(10, 0.65, 1, 0.5)))",
     "radiusUniform": "lerp(10, 16, anim(expanded, spring(10, 0.65, 1, 0.5)))"
   }
   ```
4. **Deslizamiento del Título con Carátula Dinámica**:
   ```json
   "expressions": {
     "groupOffsetX": "lerp(lerp(-82, -32, anim(hasCover, spring(10, 0.65, 1, 0.5))), 56, anim(expanded, spring(10, 0.65, 1, 0.5)))",
     "groupOffsetY": "lerp(-10, -122, anim(expanded, spring(10, 0.65, 1, 0.5)))",
     "width": "lerp(218, 300, anim(expanded, spring(10, 0.65, 1, 0.5)))",
     "fontSize": "lerp(13, 15, anim(expanded, spring(10, 0.65, 1, 0.5)))"
   }
   ```
5. **Barra de Progreso y Crecimiento Anclado a la Izquierda**:
   ```json
   "expressions": {
     "width": "300 * mediaProgress",
     "groupOffsetX": "56 - 150 + (300 * mediaProgress) / 2"
   }
   ```
6. **Aparición Escalonada (Stagger) de Nuevos Controles**:
   Los botones `media_shuffle`, `media_loop`, `media_pos` y la barra de progreso comparten:
   `"visibleCondition": "hasMedia && expanded"`
   Con retardos escalonados `fadeDelayMs: 60`, `fadeDelayMs: 80`, `fadeDelayMs: 100`, `fadeDelayMs: 140`.

---

## 10.5. Receta: Reloj Analógico Completo con Manecillas y Sistema de Pivote

Gracias al sistema universal de pivote (`pivotX`, `pivotY`) y las funciones de tiempo, cualquier figura geométrica (rectángulo, cápsula o SVG) puede convertirse en una manecilla de reloj con anclaje físico preciso:

1. **Configurar el Punto de Pivote (Anclaje)**:
   - Para que una aguja gire alrededor de su base inferior (eje central del reloj), asigna `pivotX: 0.5` y `pivotY: 1.0` (o `0.85` si la manecilla tiene contrapeso inferior).
   - En el inspector, pulsa el botón inferior-centro de la cuadrícula 3x3 de pivote.

2. **Manecilla de Horas (Horario)**:
   - Posición: Centrada en el dial del reloj (`posX_ratio: 0.5, posY_ratio: 0.5`).
   - Dimensiones: Ancho `6 px`, Alto `70 px`.
   - Pivote: `pivotX: 0.5, pivotY: 1.0`
   - Expresión de rotación:
     ```
     timeHour(true)
     ```
     O alternativamente con variables puras: `(hour % 12) * 30 + minute * 0.5`.

3. **Manecilla de Minutos (Minutero)**:
   - Dimensiones: Ancho `4 px`, Alto `110 px`.
   - Pivote: `pivotX: 0.5, pivotY: 1.0`
   - Expresión de rotación:
     ```
     timeMinute(true)
     ```
     O alternativamente: `minute * 6 + second * 0.1`.

4. **Manecilla de Segundos (Segundero)**:
   - Dimensiones: Ancho `2 px`, Alto `130 px`, con color de acento o advertencia.
   - Pivote: `pivotX: 0.5, pivotY: 0.85` (sobresale un 15% como contrapeso hacia abajo).
   - Expresión de rotación:
     - Movimiento continuo suave: `timeSecond(true)`
     - Movimiento mecánico discreto (1Hz): `timeSecond()` o `second * 6`

5. **Simulación en Tiempo Real**:
   - En la pestaña **Simulador de Estado (F8)**, arrastra los sliders de `hour`, `minute` o `second` para verificar visualmente que las agujas apuntan exactamente a la hora simulada.

---

## 11. Tabla de Compatibilidad

| Característica / Token | Soporte Anidado | Solo como Raíz | Notas |
| :--- | :---: | :---: | :--- |
| Operadores aritméticos (`+`, `-`, `*`, `/`, `%`) | Sí | Sí | Precedencia algebraica estándar |
| Operadores relacionales y lógicos (`==`, `<`, `&&`, `!`) | Sí | Sí | Evaluados en expresiones booleanas |
| Operador ternario (`? :`) | Sí | Sí | Alternancia condicional directa |
| `clamp`, `lerp`, `map`, `min`, `max`, `abs`, `round` | Sí | Sí | Funciones matemáticas puras |
| `step`, `smoothstep`, `mod`, `pow`, `sqrt`, `floor`, `ceil`, `sign` | Sí | Sí | Funciones matemáticas avanzadas |
| `ease(curva, t)` | Sí | Sí | Curvas Penner / Bézier |
| `anim(variable, [spring])` | Sí | Sí | Generador de señal continua 0..1 |
| `prop(alias, propName)` | Sí | Sí | Consulta de valor de otro elemento |
| `when(cond, valTrue, valFalse)` | Instantáneo | Con transición | Suavizado requiere `anim()` en forma anidada |
| `follow(expr, motion)` | No | **Sí** | Suavizador continuo de señal reactiva |
| `hover(normal, hover, ...)` | No | **Sí** | Interacción reactiva de cursor |
| `press(normal, press, ...)` | No | **Sí** | Feedback táctil inmediato |
| `toggle`, `cycle`, `stepToggle` | No | **Sí** | Alternancia por clic directo |
| `once(desde, hasta, ...)` | No | **Sí** | Transición de aparición inicial única |
| `spin`, `pulse`, `osc`, `wiggle` | Sí | Sí | Calculadas a partir de `LockClock.t` |
| `remapClamp`, `saw`, `triangle`, `pingpong`, `stagger`, `smooth` | Sí | Sí | Ondas periódicas, remapeo acotado y suavizado |
| `alpha`, `lighten`, `darken`, `mediaAccent` | Sí (color) | Sí | Modificadores y acento dinámico de portada en color |

---

## 12. Referencia Rápida — Macros, Variables, Colores y Widgets Dinámicos (Fase 4)

- **Macros Nativos Seguros (`$MACRO`, cero shell)**:
  - Identidad y Sistema: `$USERNAME`, `$USER`, `$HOSTNAME`, `$HOST`, `$DISTRO`, `$KERNEL`, `$UPTIME`, `$CPU`, `$RAM`
  - Fecha y Clima: `$DATETIME`, `$DATE`, `$DAY`, `$MONTH`, `$YEAR`, `$CITY`, `$WEATHER_TEMP`, `$TEMP_FEELS`, `$WEATHER_DESC`
  - Multimedia y Estado: `$TRACK`, `$ARTIST`, `$ALBUM`, `$LYRIC`, `$BATTERY`, `$NOTIFS`
- **Variables Reactivas del Entorno (`LockEnv` / Simulador F8)**:
  - Audio / Privacidad / Estado: `isMuted`, `isRecording`, `isMicActive`, `notifCount`, `isDnd`
  - Ambiente / Sistema: `isNight`, `dayProgress` (0..1), `weatherTemp`, `cpuUsage`, `ramUsage`
  - Autenticación en Vivo: `passwordLength`, `isTypingPassword`, `authState` (`"idle" | "typing" | "checking" | "fail"`)
  - Colores Semánticos en Expresiones: `mediaAccent` (extraído por `MediaColors`) + `alpha(col, a)`, `lighten(col, amt)`, `darken(col, amt)`
- **Widgets Dinámicos Especializados**:
  - `progress_widget`: Barra o anillo radial vinculado a `mediaProgress`, `battery`, `cpuUsage`, `ramUsage`, `dayProgress`, `volume` o fórmula personalizada (`expressions.progressValue`).
  - `media_lyrics`: Letras sincronizadas de `LyricsService` con respaldo en título multimedia.
  - `user_avatar`: Avatar circular recortado con fallback en inicial de `UserInfo`.
  - `notif_badge`: Badge con conteo real `notifCount`, indicador `DND` y ocultamiento automático opcional.
  - `status_pill`: Píldora reactiva para Wi-Fi/Ethernet, Bluetooth, Batería, Grabación, Micrófono o No Molestar.

---

## 13. Audio Reactivo, Sensores de Hardware/Red y Variables por Monitor (Fase 6)

- **Audio Reactivo bajo Demanda (`PwNodePeakMonitor` + `cava`)**:
  - `audioPeak`: Nivel de salida global en tiempo real (`0.0` a `1.0`). Solo activo cuando `lockActive && isAudioPlaying && !gamemodeActive` y existe al menos un widget o expresión que lo lea.
  - `audioBand(band, [min], [max])`: Bandas de espectro de frecuencia (`0..15`, sub-graves → agudos) mapeadas a `[min, max]` (default `0..1`). Usa `cava` cuando está disponible o síntesis armónica desde `audioPeak`. Ejemplo de ecualizador en barra: `height: audioBand(0, 10, 140)`.
  - `audioBands`: Arreglo completo de las 16 bandas normalizadas.
- **Sensores de Temperatura, Red y VPN (solo activos si se usan)**:
  - `cpuTemp`, `gpuTemp`: Temperaturas en °C leídas de `hwmon` (`k10temp`/`coretemp`, `amdgpu`/`i915`/`nouveau`) o `thermal_zone`.
  - `netDownKbps`, `netUpKbps`: Tasa de descarga/subida de red en `KB/s` vía `/proc/net/dev`.
  - `isWifiConnected`, `wifiSignal` (`0..100`), `wifiSsid`, `isVpnActive` (`0/1`, interfaces `tun`/`wg`/`tailscale` activas en `/proc/net/route`).
  - Macros rápidos para texto: `$CPU_TEMP`, `$GPU_TEMP`, `$NET_DOWN`, `$NET_UP`, `$WIFI_SSID`.
- **Reloj Analógico Editable (Grupo)**:
  - La plantilla **Analog Clock** crea un grupo de figuras puras con las fórmulas `sin(timeHour(true) * 0.0174533) * r`, `-cos(...) * r` y `rotation: timeHour(true)` (junto a `timeMinute(true)` y `timeSecond(false)`).
- **Contexto Multi-Monitor por Superficie (`LockSurface`)**:
  - `surfaceW`, `surfaceH`: Dimensiones lógicas exactas del monitor donde se renderiza cada elemento.
  - `aspectRatio`: Relación de aspecto (`surfaceW / surfaceH`, ej. `1.78` o `0.56`).
  - `isPortrait`: `1` en pantallas verticales (`surfaceH > surfaceW`), `0` en horizontales. Ejemplo: `when(isPortrait, surfaceW * 0.85, 380)`.
  - `isFocusedScreen`: `1` si ese monitor tiene actualmente el foco en el compositor, `0` en caso contrario.
