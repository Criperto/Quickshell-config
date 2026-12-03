# CripertoShell Lockscreen — Complete Guide / Guía Completa (EN & ES)

> **Language / Idioma:**
> - [**English Guide (Full Reference)**](#english-guide)
> - [**Guía Completa en Español**](#gu%C3%ADa-en-espa%C3%B1ol)

---

<a id="english-guide"></a>
# English Guide — Lockscreen Studio & Expression Engine V2

## Table of Contents (EN)
1. [Editor Overview & Shortcuts](#en-editor)
2. [Responsive Layout: Edge Anchors, Scale Modes & Viewport Simulator (Schema V2)](#en-responsive)
3. [Widgets Catalog, Bento Architecture & Advanced Systems](#en-widgets)
4. [Liquid Glass, Frosted Blur & Depth Cutout (`wallpaper_mask`)](#en-effects)
5. [Dynamic Notifications & Custom Template Groups](#en-notifications)
6. [Expression Engine V2, Springs, Functions & Hitbox Actions](#en-expressions)
7. [Context Variables, Audio Spectrum (`cava`), Hardware Sensors & Text Macros](#en-context)
8. [Recipes: Bento Expandable Media Player & Analog Clock](#en-recipes)

---

<a id="en-editor"></a>
## 1. Editor Overview & Shortcuts

Launch the visual Lockscreen Editor directly on Wayland (`QS_LOCK_EDIT=1`), edit non-destructively with Undo/Redo diff history, crash-safe autosave recovery, thumbnails, and preset JSON import/export (`$XDG_CONFIG_HOME/cripertoshell/presets/lockscreens/`).

### Keyboard & Mouse Shortcuts
| Category | Shortcut | Action |
| :--- | :--- | :--- |
| **Panels & View** | `F1` / `Ctrl+H` | Hide or show bottom bar |
| | `F2` / `H` | Hide HUD and preview interactive lockscreen |
| | `F3` / `L` | Toggle **Layers** panel |
| | `F4` / `P` | Toggle **Inspector** panel |
| | `F5` / `G` | Toggle composition guidelines (thirds, center, safe zone) |
| | `F6` / `R` | Reset canvas Zoom & Pan |
| | `F7` / `X` | Toggle live wallpaper Parallax preview |
| | `F8` / `T` | Toggle interactive Password / State Simulator |
| **Editing** | `Ctrl+S` | Save current preset |
| | `Ctrl+Z` / `Ctrl+Y` | Undo / Redo |
| | `Ctrl+C` / `Ctrl+V` | Copy / Paste selected objects |
| | `Ctrl+D` | Duplicate selection |
| | `Ctrl+G` | Group / ungroup selection |
| | `Del` | Delete selected object(s) |
| | `Arrow Keys` (`+Shift`) | Nudge 1 px (`10 px` with `Shift`) |
| | `[` / `]` | Lower / Raise Z-order |
| **Canvas** | `Ctrl + Wheel` | Zoom toward cursor |
| | `Space + Drag` / `Middle Drag` | Pan canvas freely |
| | `Shift + Drag` | Constrain drag axis / proportional corner scale |
| | `Esc` | Deselect or exit test mode |

---

<a id="en-responsive"></a>
## 2. Responsive Layout: Edge Anchors, Scale Modes & Viewport Simulator (Schema V2)

Lockscreen presets (`schemaVersion: 2`) store their authoring design dimensions (`refWidth`, `refHeight`, default `1920 × 1080`) so any preset adapts cleanly across `720p`, `16:10`, `21:9` Ultrawide, `4K` HiDPI (`1.5×`, `2×`), and Portrait (`1080 × 1920`) monitors without overlapping or turning microscopic/giant.

### A. Screen Positioning Modes (`positionMode`)
Found for top-level elements and groups inside **Inspector → Position, Scale & Pivot**:
1. **`ratio` (Ratio %):** Stores normalized percentages (`posX_ratio`, `posY_ratio`) relative to the screen width and height. Best for wallpaper-centered focal items.
2. **`anchor` (Edge / Corner Anchor):** Pins the element to one of the 9 cardinal points in the **3×3 Screen Anchor Grid** (`anchorX`, `anchorY` in `{0.0, 0.5, 1.0}`) plus scaled pixel offsets (`anchorOffsetX`, `anchorOffsetY`):
   ```text
   resolvedX = anchorX * screenWidth  + anchorOffsetX * effectiveMonitorScale
   resolvedY = anchorY * screenHeight + anchorOffsetY * effectiveMonitorScale
   ```
   - **Why use Edge Anchors?** On ultrawide monitors (`2560×1080`, `3440×1440`) or portrait panels (`1080×1920`), edge-anchored bars (like the Bento clock at Top-Center `(0.5, 0)`, Media player at Bottom-Left `(0, 1)`, Password pill at Bottom-Center `(0.5, 1)`, and Power dock at Bottom-Right `(1, 1)`) keep crisp, consistent screen-edge margins instead of drifting toward the center!
   - Switching between `Ratio %` and `Edge Anchor` (or clicking any cell in the 3×3 grid) automatically converts offsets to preserve the widget's visual position on the active viewport.

### B. Proportional Scaling (`responsiveScale` & `scaleMode`)
Configured in **Inspector → Screen & Identity**:
- **Proportional Scaling (Auto DPI) (`responsiveScale`):** When enabled on a group or standalone element (and propagated automatically to group children), widget dimensions, fonts, borders, shadows, corner radii, and anchor/group offsets multiply by `effectiveMonitorScale`.
- **Scaling Criterion (`scaleMode`):**
  - `fitMin` (**Auto Fit**, default): `min((screenWidth * displayScale) / refWidth, (screenHeight * displayScale) / refHeight)` capped safely in logical pixels (`min(..., screenWidth / (0.60 * refWidth), screenHeight / (0.52 * refHeight))` when `displayScale > 1.0`) — preserves the compositor's HiDPI/fractional monitor scale (e.g., increasing Hyprland scale from `1.00×` to `1.60×` on `2560×1080` or `3440×1440` enlarges the lockscreen visually by `+60%` instead of cancelling out to `1.0×`), while preventing edge clipping and cross-widget overlaps on extreme scales.
  - `height` (**Height**): `(screenHeight * displayScale) / refHeight` (with the same anti-clipping safety cap).
  - `width` (**Width**): `(screenWidth * displayScale) / refWidth` (with the same anti-clipping safety cap).
  - `none` (**1:1 DPI**): Keeps exact `1.0` logical factor regardless of screen size.

### C. Multi-Monitor Targeting & Focus Modes
- **Target Screen (`targetScreen`):** `all`, `primary`, `secondary`, `portrait`, `landscape`, or a specific Wayland output name (`DP-1`, `HDMI-A-1`) with EDID description fallback (`targetScreenDesc`).
- **Focus Mode (`focusMode`):** `always`, `focused_only` (only shown on the monitor currently under cursor/focus), or `ambient_only` (shown on secondary monitors).

### D. Resolution & Scale Simulator (`BottomHintBar`)
Click the monitor pill in the bottom dock to simulate:
- **Presets:** `Native`, `720p (1280×720)`, `Laptop (1366×768)`, `1080p (1920×1080)`, `1440p (2560×1440)`, `4K (3840×2160)`, `Ultrawide (3440×1440)`, `Portrait (1080×1920)`.
- **Display Scale (HiDPI):** `1×`, `1.25×`, `1.5×`, `1.75×`, `2×`, or any custom factor `0.5×–3.0×` (`logicalSize = baseResolution / scale`), preserving fractional HiDPI scaling (`monitorScale` / `displayScale` variables available in expressions), updating `screenDpr` supersampling, and displaying both logical `Fit` and resulting visual multiplier (`1.60×`).
- **Custom W × H & Orientation Flip (`Rotate W↔H`):** Test arbitrary aspect ratios or portrait rotation in one click.

---

<a id="en-widgets"></a>
## 3. Widgets Catalog, Bento Architecture & Advanced Systems

| Category | Widget Types | Highlights |
| :--- | :--- | :--- |
| **Time & Text** | `clock`, `date`, `custom_text` | Formats `0..10` (digital split digits, full dates), system/custom fonts, marquee scroll, `$MACROS`, `{{ expr }}`, `{cmd}`. |
| **Structure** | `group`, `shape` | Hierarchical groups with `state`, unified/independent corners, rectangle/circle/arc/polygon/star, vector gradients. |
| **Authentication** | `password_input`, `password_submit`, `auth_feedback` | Interactive lock input, custom glyph group support (`isPasswordShapesGroup`), auto fingerprint icon (`fingerprint.svg` / `fingerprint-off.svg` when empty & HW ready), `$WRONG_PASS`, `$PAM_MSG`, `$FAILLOCK`, `$CAPSLOCK`, `$POWER_ACTION`. |
| **Media (MPRIS)** | `media` (card), `media_art`, `media_title`, `media_artist`, `media_position`, `media_duration`, `media_prev`, `media_play_pause`, `media_next`, `media_shuffle`, `media_loop`, `media_lyrics` | Modular Bento widgets with `CrispSvgIcon` supersampled 256×256 SVG buffers (no pixelation on editor zoom), album `mediaAccent`, synced LRC lyrics, auto-hide options. |
| **Power Actions** | `power_shutdown`, `power_reboot`, `power_suspend`, `power_logout`, `power_button` | Respects `requirePowerAuth` in `lockscreen.conf`; pending action prompts password/fingerprint cleanly. |
| **Sensors & Status** | `weather_temp`, `weather_icon`, `battery`, `progress_widget`, `user_avatar`, `status_pill` | Radial/bar progress (`mediaProgress`, `battery`, `cpuUsage`, `ramUsage`, `dayProgress`, `volume`, or custom formula), status pills (`wifi`, `bluetooth`, `battery`, `recording`, `mic`, `dnd`, `kbd`/`keyboard` layout switcher). |
| **Notifications** | `notif_badge`, `notif_list`, `notif_icon` | Full read + unread sync across compositor daemon (`NotificationStore` IPC bridge), DND state, privacy modes, swipe/X dismiss. |
| **Masking** | `wallpaper_mask` | AI background segmentation foreground cutout with choke, feather, inversion, and per-monitor/wallpaper caching. |

### Custom Password Glyphs (`isPasswordShapesGroup`)
Create a `group` marked `isPasswordShapesGroup: true` (placed offscreen, e.g., hidden during live unlock/test) containing shape styles, then point `password_input.glyphGroupId` to that group and enable `useCustomShapes: true`. Glyphs cycle sequentially or deterministically per typed character using `once(...)` entrance morphs!

---

<a id="en-effects"></a>
## 4. Liquid Glass, Frosted Blur & Depth Cutout (`wallpaper_mask`)

- **Shared FBO Architecture:** All `LockLiquidGlass` and Frosted Blur widgets share a single screen-level `ShaderEffectSource` per lockscreen surface (`sharedWallpaperGlassSource` / `sharedBlurredWallpaperSource`) and automatically disable heavy shader passes when **Gamemode** is active.
- **Liquid Glass Parameters:** `liquidBezel`, `liquidThickness`, `liquidIor` (refraction index), `liquidDispersion`, `liquidFrost`, `liquidSaturation`, `liquidRim`, `liquidLightAngle`, `liquidTintAmount` (supports solid colors and gradient textures).
- **Depth Cutout (`wallpaper_mask`):**
  - Target any object or group via `maskTargetIds`.
  - **`depthCutoutMode` on Clocks/Widgets:**
    - `normal`: Standard cutout masking.
    - `limit_50` (**Smart Occlusion Threshold**): Measures pixel occlusion (`depthCutoutThreshold`, default `50%`). On Clocks and Text widgets, **Smart Character Pass** evaluates occlusion per individual glyph/character so unobscured digits sit in front while occluded digits tuck cleanly behind the wallpaper subject!

---

<a id="en-notifications"></a>
## 5. Dynamic Notifications & Custom Template Groups

- **IPC & State Protection:** Both the standalone lockscreen (`wl-session-lock`) and editor preview (`QS_LOCK_EDIT=1`) synchronize notifications via `LockEnv` without claiming `org.freedesktop.Notifications` away from the main shell daemon, displaying **both unread and persisted read notifications**.
- **Template Groups (`isNotifTemplateGroup: true`):**
  Design any visual group containing shapes, text, icons, and dismiss buttons, then link it to a `notif_list` via `templateGroupId`.
  - Template placeholders are preserved literally while editing and only hidden during interactive test (`Probar` / `F8`) or real lock.
  - **Supported Text Placeholders:** `{notif.app}` / `{notif.appName}`, `{notif.title}`, `{notif.content}` / `{notif.body}`, `{notif.time}`, `{notif.index}`, `{notif.urgency}`.
  - **Image Roles (`notif_icon`):** `notifImageRole: "appIcon"` (application icon with accent fallback) or `"image"` (attachment/preview image).
  - **Privacy Modes (`privacyOverride`):** `inherit` (follows global `notifPrivacyMode`), `full`, `hide_body` (hides body with localized lock message), `count_only`.
  - **Dismiss & Actions:** Configure `dismissMode` (`"swipe"`, `"button"`, `"both"`), `swipeThreshold`, `flowDirection` (`"top_to_bottom"` | `"bottom_to_top"`), `stackEffect` (`"list"` | `"fade"` | `"scale"`), and assign `actions.onTap: "notif('dismiss')"` or `"notif('clear_all')"` on template buttons (`allowNotifDismissOnLock` controls lockscreen dismiss permission).

---

<a id="en-expressions"></a>
## 6. Expression Engine V2, Springs, Functions & Hitbox Actions

### Where to Use Expressions
- **Numeric Sliders (`[fx]` badge):** Click the numeric value in any `KitchenSinkSlider`, type an expression, press `Enter`. Clear or type a plain number to revert to static mode.
- **Colors (`ColorExpressionInput`):** Accepts `#hex`, theme tokens (`accent`, `text`, `surface`, `background`, `border`, `muted`, `color1..color15`, `mediaAccent`), or formulas like `mix(...)`, `hover(...)`, `alpha(...)`.
- **Conditional Visibility (`visibleCondition`):** Boolean expression checked before rendering (e.g. `"hasMedia && expanded"`), with configurable `fadeInMs`, `fadeOutMs`, and `fadeDelayMs` (ideal for staggered animations).
- **Rich Text Inputs (`custom_text`):** Mix static labels, `$MACROS`, inline `{{ expr }}`, and `{whitelisted cmd}`.

### Operator Precedence
1. `()` Grouping · 2. `!`, `+`, `-` Unary · 3. `*`, `/`, `%` · 4. `+`, `-` · 5. `<`, `<=`, `>`, `>=` · 6. `==`, `!=` · 7. `&&` · 8. `||` · 9. `? :` Ternary. Scientific notation (`1e-3`) is supported.

### Physical Springs & Motion Curves
- `spring(tension=10, damping=0.65, mass=1, [epsilon])` — 2nd-order damped harmonic oscillator.
- **Built-in Spring Presets:** `springsmooth`, `springsoft`, `spring`, `springsnappy`, `springbouncy`.
- `anim(conditionOrVar, [motion], [delayMs])` — drives a smooth `0.0 → 1.0` progress signal.
- `morph(conditionOrVar, fromVal, toVal, [motion], [delayMs])` — directly interpolates between two values using springs or easing curves.
- `follow(expr, [motion])` — root token making any property continuously track an arbitrary reactive expression with spring damping.
- **Cubic Bezier & Named Easing Curves:** `material` / `standard` (`0.2,0,0,1`), `decelerate` / `emphasized` (`0,0,0.2,1`), `accelerate` (`0.4,0,1,1`), `linear`, `inQuad`, `outQuad`, `inOutQuad`, `inCubic`, `outCubic`, `inOutCubic`, `inBack`, `outBack`, `inBounce`, `outBounce`, or `bezier(x1, y1, x2, y2)`.

### Function Catalog
| Category | Functions |
| :--- | :--- |
| **Conditional / Text** | `when(cond, t, f, [ms], [ease])`, `if(...)`, `whenText(cond, t, [f])`, `join(sep, a, b, ...)`, `firstNonEmpty(a, b, ...)`, `plural(n, singular, pluralText)` |
| **Math & Waves** | `clamp(v, min, max)`, `lerp(a, b, t)`, `map(v, i0, i1, o0, o1)`, `remapClamp(...)`, `step(edge, x)`, `smoothstep(e0, e1, x)`, `smooth(e0, e1, x)`, `mod(x, y)`, `pow`, `sqrt`, `floor`, `ceil`, `round`, `abs`, `sign`, `min`, `max`, `sin(f, [amp])`, `cos(f, [amp])`, `saw(t, [p], [min], [max])`, `triangle(t, [p], [min], [max])`, `pingpong(t, [len])`, `stagger(idx, delay, dur, t)`, `ease(curve, t)` |
| **State & Cross-Element** | `state('var')`, `prop('alias', 'width'\|'height'\|...)` |
| **Colors** | `mix(colA, colB, t)`, `alpha(col, a)`, `lighten(col, amt)`, `darken(col, amt)` |
| **Kinematics & Analog Clock** | `timeSecond([smooth])`, `timeMinute([smooth])`, `timeHour([smooth])`, `timeHour24([smooth])`, `spin(degPerSec)`, `pulse(min, max, [period], [ease])`, `osc(min, max, [period], [ease])`, `wiggle(freq, amp)`, `add(step, intervalSec)`, `random(min, max, [intervalSec])` |
| **Root Interaction** *(one per property)* | `once(from, to, [ms], [delay], [ease])` / `intro(...)`, `hover(rest, over, [ms], [ease])`, `press(rest, down, [ms])`, `toggle(a, b, [ms], [ease])`, `cycle(v1, v2, ...)`, `stepToggle(step, [max])` |

### Hitbox & Actions (`LockActions`)
Events: `onTap`, `onTapOutside`, `onHoverEnter`, `onHoverExit`. Hitbox fields: `enabled`, `mode` (`"rect"` | `"circle"`), `cursor`, `consume`, `enabledWhen`.

| Action | Description |
| :--- | :--- |
| `set(var, val)` / `flip(var)` / `inc(var, [delta])` | Mutate group or root (`@`) reactive state (`LockStateStore`) |
| `cyclestate(var, v1, v2, ...)` / `reset([scope])` | Cycle through discrete states or reset variables |
| `delay(ms, action)` / `cancel()` | Schedule / cancel delayed actions |
| `media("play_pause" \| "next" \| "prev" \| "shuffle" \| "loop")` | Dispatch MPRIS command |
| `fire(alias, "onTap")` | Trigger another element's event by its `alias` |
| `kblayout("next" \| "prev" \| index)` | Switch Hyprland XKB keyboard layout |
| `notif("dismiss" \| "clear_all")` | Dismiss a notification card or clear all (when allowed on lock) |

---

<a id="en-context"></a>
## 7. Context Variables, Audio Spectrum (`cava`), Hardware Sensors & Text Macros

### Built-in Expression Variables (`LockEnv`)
- **Media:** `hasMedia`, `isPlaying` / `isAudioPlaying`, `hasCover`, `mediaProgress`, `mediaPosition`, `mediaLength`, `isShuffle`, `isLoop`, `canNext`, `canPrev`, `mediaAccent`.
- **Audio Visualizer (Zero-Idle-CPU):** Only runs when `lockActive && isAudioPlaying && !gamemodeActive` AND a widget/expression consumes it:
  - `audioPeak`: Master Pipewire output level (`0.0..1.0`).
  - `audioBand(band, [min=0], [max=1])`: Live frequency spectrum band `0..15` (sub-bass → treble) powered by `cava` (with harmonic synthesis fallback). Example equalizer bar height: `audioBand(0, 10, 140)`.
  - `audioBands`: Full 16-band normalized array.
- **Hardware & Network Sensors (Demand-Gated):**
  - `cpuUsage` (`0..100`), `ramUsage` (`0..100`), `cpuTemp` (`°C`), `gpuTemp` (`°C`), `netDownKbps`, `netUpKbps`, `isWifiConnected`, `wifiSignal` (`0..100`), `wifiSsid`, `isVpnActive`, `uptimeText`.
- **Power & System State:** `battery` (`batteryLevel`), `hasBattery`, `isCharging`, `volume`, `isMuted`, `isRecording`, `isMicActive`, `notifCount`, `notifUnreadCount`, `isDnd`, `isNight`, `dayProgress`, `weatherTemp`.
- **Auth & Input:** `passwordLength`, `isTypingPassword`, `authState` (`"idle" | "typing" | "checking" | "fail"`), `isWrongPassword`, `isCapsLock`, `hasPendingPowerAction`, `fingerprintAvailable`, `fingerprintScanning`, `fingerprintState`, `keyboardLayout`, `keyboardLayoutFull`.
- **Time & Interaction:** `t`, `hour`, `minute`, `second`, `isHovered`, `isPressed`, `baseValue`.
- **Per-Surface Multi-Monitor Context:** `surfaceW` / `screenW`, `surfaceH` / `screenH`, `aspectRatio`, `isPortrait` (`0 | 1`), `isFocusedScreen` (`0 | 1`), `monitorScale`, `displayScale`.

### Safe Text Macros (`$MACRO`) & Whitelisted `{command}`
- **User & System:** `$USERNAME`, `$USER`, `$HOSTNAME`, `$HOST`, `$DISTRO`, `$KERNEL`, `$UPTIME`, `$CPU`, `$RAM`, `$CPU_TEMP`, `$GPU_TEMP`, `$NET_DOWN`, `$NET_UP`, `$WIFI_SSID`
- **Date, Weather, Media & Count:** `$DATETIME`, `$DATE`, `$DAY`, `$MONTH`, `$YEAR`, `$CITY`, `$WEATHER_TEMP`, `$TEMP_FEELS`, `$WEATHER_DESC`, `$TRACK`, `$ARTIST`, `$ALBUM`, `$LYRIC`, `$BATTERY`, `$NOTIFS`
- **Auth & Input:** `$WRONG_PASS`, `$CAPSLOCK`, `$PAM_MSG`, `$FAILLOCK`, `$POWER_ACTION`, `$FINGERPRINT`, `$KB_LAYOUT`, `$KB_LAYOUT_FULL`
- **Commands (`{cmd}`):** Executed without `/bin/sh` against a strict binary allowlist (`date`, `uptime`, `uname`, `whoami`, `hostname`, `echo`, `printf`, `free`, `df`, `sensors`, `playerctl status|metadata|position`, and `cat` restricted to `/sys/class/power_supply/`, `/sys/class/thermal/`, `/proc/loadavg`, `/proc/uptime`, `/proc/meminfo`). Shell metacharacters (`|`, `;`, `&&`, `` ` ``, `$()`, `>`, `<`) are blocked.

---

<a id="en-recipes"></a>
## 8. Recipes: Bento Expandable Media Player & Analog Clock

### A. Expandable Bento Player (`group_media_b3` in `default.json` / `default_liquidglass.json`)
- **Group anchor:** `positionMode: "anchor"`, `anchorX: 0`, `anchorY: 1`, `anchorOffsetX: 264`, `anchorOffsetY: -38`, `state: { "expanded": 0 }`.
- **Background shape:** `"hitbox": { "enabled": true, "mode": "rect", "cursor": "pointer", "consume": true, "enabledWhen": "hasMedia" }`, `"actions": { "onTap": "flip(expanded)", "onTapOutside": "set(expanded, 0)", "onHoverExit": "delay(5000, set(expanded, 0))", "onHoverEnter": "cancel()" }`, plus:
  ```json
  "expressions": {
    "width": "morph(expanded, 340, 340, springsmooth)",
    "height": "morph(expanded, 54, 192, springsmooth)",
    "groupOffsetY": "morph(expanded, 0, -69, springsmooth)",
    "radiusUniform": "morph(expanded, 20, 18, springsmooth)",
    "hitboxWidth": "morph(expanded, 210, 340, springsmooth)",
    "hitboxOffsetX": "morph(expanded, -65, 0, springsmooth)"
  }
  ```
- **Left-anchored progress bar fill:**
  ```json
  "expressions": {
    "width": "304 * mediaProgress",
    "groupOffsetX": "-152 + (304 * mediaProgress) / 2",
    "groupOffsetY": "morph(expanded, 0, -52, springsmooth)",
    "elementOpacity": "morph(expanded, 0.0, 1.0, springsmooth)"
  }
  ```

### B. Analog Clock with Bottom-Anchored Hands (`pivotY: 1.0`)
1. Place hands centered on the dial (`groupOffsetX: 0, groupOffsetY: 0`).
2. Select bottom-center on the **3×3 Pivot Grid** (`pivotX: 0.5, pivotY: 1.0`, or `0.85` for a second hand with counterweight) with **Lock visual position** enabled.
3. Assign `rotation` expressions: Hour `timeHour(true)`, Minute `timeMinute(true)`, Second smooth `timeSecond(true)` or mechanical 1 Hz `timeSecond(false)`.
4. Verify in real time using the **State Simulator (`F8`)** time sliders!

---

<a id="guía-en-español"></a>
# Guía en Español — Studio de Lockscreen y Motor de Expresiones V2

## Índice de Contenidos (ES)
1. [Visión General del Editor y Atajos](#es-editor)
2. [Diseño Responsivo: Anclas a Bordes, Criterios de Escala y Simulador de Viewport (Schema V2)](#es-responsivo)
3. [Catálogo de Widgets, Arquitectura Bento y Sistemas Avanzados](#es-widgets)
4. [Liquid Glass, Desenfoque Compartido y Recorte de Profundidad (`wallpaper_mask`)](#es-efectos)
5. [Notificaciones Dinámicas y Grupos Plantilla](#es-notificaciones)
6. [Motor de Expresiones V2, Resortes físicos, Funciones y Acciones](#es-expresiones)
7. [Variables de Contexto, Espectro de Audio (`cava`), Sensores de Hardware y Macros](#es-contexto)
8. [Recetas Prácticas: Reproductor Bento Expandible y Reloj Analógico](#es-recetas)

---

<a id="es-editor"></a>
## 1. Visión General del Editor y Atajos

El editor visual de Lockscreen se ejecuta nativamente en Wayland (`QS_LOCK_EDIT=1`) con historial diferencial (Deshacer/Rehacer), recuperación por autoguardado tras cierres inesperados, miniaturas automáticas e importación/exportación JSON en `$XDG_CONFIG_HOME/cripertoshell/presets/lockscreens/`.

### Atajos de Teclado y Ratón
| Categoría | Atajo | Acción |
| :--- | :--- | :--- |
| **Paneles y Vista** | `F1` / `Ctrl+H` | Ocultar o mostrar barra inferior |
| | `F2` / `H` | Ocultar HUD y probar el fondo/interacción |
| | `F3` / `L` | Mostrar u ocultar panel de **Capas** |
| | `F4` / `P` | Mostrar u ocultar panel **Inspector** |
| | `F5` / `G` | Guías de encuadre (tercios, eje central, zona segura) |
| | `F6` / `R` | Reiniciar Zoom y Paneo |
| | `F7` / `X` | Previsualizar Parallax del fondo |
| | `F8` / `T` | Probar contraseña / abrir Simulador de Estado |
| **Edición** | `Ctrl+S` | Guardar preset actual |
| | `Ctrl+Z` / `Ctrl+Y` | Deshacer / Rehacer |
| | `Ctrl+C` / `Ctrl+V` | Copiar / Pegar elemento(s) |
| | `Ctrl+D` | Duplicar selección |
| | `Ctrl+G` | Agrupar / desagrupar selección |
| | `Supr` (`Del`) | Eliminar selección |
| | `Flechas` (`+Shift`) | Mover 1 px (`10 px` con `Shift`) |
| | `[` / `]` | Bajar / Subir orden Z |
| **Lienzo** | `Ctrl + Rueda` | Hacer Zoom hacia el cursor |
| | `Espacio + Arrastrar` / `Botón Central` | Mover lienzo libremente |
| | `Shift + Arrastrar` | Bloquear eje o escalar proporcionalmente |
| | `Esc` | Deseleccionar o salir del modo Probar |

---

<a id="es-responsivo"></a>
## 2. Diseño Responsivo: Anclas a Bordes, Criterios de Escala y Simulador de Viewport (Schema V2)

Los presets V2 (`schemaVersion: 2`) guardan su resolución de diseño de referencia (`refWidth`, `refHeight`, por defecto `1920 × 1080`) para adaptarse sin desbordes ni solapamientos a monitores `720p`, `16:10`, Ultrawide `21:9`, `4K` HiDPI (`1.5×`, `2×`) y pantallas verticales (`1080 × 1920`).

### A. Modos de Posicionamiento (`positionMode`)
Disponible para elementos raíz y grupos en **Inspector → Posición, Escala y Pivote**:
1. **`ratio` (Proporción %):** Posiciona el centro mediante fracciones normalizadas (`posX_ratio`, `posY_ratio`) respecto al ancho y alto lógico de la pantalla.
2. **`anchor` (Ancla a Borde / Esquina):** Fija el objeto a uno de los 9 puntos de referencia de la **cuadrícula 3×3 de Ancla de Pantalla** (`anchorX`, `anchorY` en `{0.0, 0.5, 1.0}`) aplicando un desfase en píxeles de referencia escalado proporcionalmente (`anchorOffsetX`, `anchorOffsetY`):
   ```text
   posX = anchorX * screenWidth  + anchorOffsetX * effectiveMonitorScale
   posY = anchorY * screenHeight + anchorOffsetY * effectiveMonitorScale
   ```
   - **¿Por qué usar Anclas?** En monitores ultrawide o verticales, los bloques anclados (como Reloj en Centro-Superior `(0.5, 0)`, Música en Inferior-Izquierda `(0, 1)`, Contraseña en Centro-Inferior `(0.5, 1)` y Energía en Inferior-Derecha `(1, 1)`) conservan siempre su distancia visual al borde correspondiente en lugar de agruparse hacia el centro o salirse del borde.
   - Al cambiar entre `Proporción %` y `Ancla a Borde` (o pulsar una celda de la cuadrícula 3×3), el editor recalcula automáticamente el desfase para conservar exactamente la posición visual actual en el lienzo.

### B. Escalado Proporcional (`responsiveScale` y `scaleMode`)
Configurable por objeto o grupo en **Inspector → Pantalla e Identidad**:
- **Escalado Proporcional Auto DPI (`responsiveScale`):** Multiplica ancho, alto, tipografías, radios de esquina, bordes, sombras y desfases internos por `effectiveMonitorScale`. Al activarlo o cambiarlo en un grupo, se hereda y sincroniza automáticamente con todos sus hijos.
- **Criterio de Escalado (`scaleMode`):**
  - `fitMin` (**Auto Ajustar**, por defecto): `min((screenWidth * displayScale) / refWidth, (screenHeight * displayScale) / refHeight)` acotado de forma segura en coordenadas lógicas (`min(..., screenWidth / (0.60 * refWidth), screenHeight / (0.52 * refHeight))` cuando `displayScale > 1.0`) — respeta la escala HiDPI/fraccional del monitor en Wayland/Hyprland (p. ej., subir la escala de `1.00×` a `1.60×` en `2560×1080` o `3440×1440` agranda el lockscreen en un `+60%` real sin anularse a `1.0×`), evitando recortes o colisiones en escalas extremas o formatos verticales/ultrawide.
  - `height` (**Altura**): `(screenHeight * displayScale) / refHeight` (con límite seguro anti-recorte).
  - `width` (**Ancho**): `(screenWidth * displayScale) / refWidth` (con límite seguro anti-recorte).
  - `none` (**1:1 DPI**): Mantiene factor lógico `1.0` fijo respecto al diseño base.

### C. Pantalla Destino y Regla de Foco
- **Pantalla Destino (`targetScreen`):** `all`, `primary`, `secondary`, `portrait`, `landscape`, o nombre exacto del monitor (`DP-1`, `HDMI-A-1`) con respaldo por descripción/EDID (`targetScreenDesc`).
- **Modo de Foco (`focusMode`):** `always`, `focused_only` (solo visible en el monitor enfocado) o `ambient_only` (solo visible en monitores secundarios).

### D. Simulador de Resoluciones, Escalas HiDPI y Orientación (`BottomHintBar`)
Desde la barra inferior puedes simular en vivo sin cambiar tu sesión de Hyprland:
- **Presets:** `Nativa`, `720p (1280×720)`, `Laptop (1366×768)`, `1080p (1920×1080)`, `1440p (2560×1440)`, `4K (3840×2160)`, `Ultrawide (3440×1440)`, `Vertical (1080×1920)`.
- **Escala de Pantalla (HiDPI):** `1×`, `1.25×`, `1.5×`, `1.75×`, `2×` o valor libre `0.5×–3.0×` (`viewportLógico = resoluciónBase / escala`), preservando la escala HiDPI/fraccional real (`monitorScale` y `displayScale` disponibles en expresiones), actualizando el supermuestreo `screenDpr` y mostrando el factor `Fit` junto al multiplicador visual resultante (`1.60×`).
- **Resolución Manual (Ancho × Alto) y Rotación (`Rotar W↔H`):** Permite validar cualquier proporción al instante.

---

<a id="es-widgets"></a>
## 3. Catálogo de Widgets, Arquitectura Bento y Sistemas Avanzados

| Categoría | Widgets | Capacidades clave |
| :--- | :--- | :--- |
| **Hora y Texto** | `clock`, `date`, `custom_text` | Formatos `0..10` (dígitos separados de hora/minuto, fechas completas), fuentes del sistema o personalizadas, desplazamiento marquee, `$MACROS`, `{{ expr }}`, `{cmd}`. |
| **Estructura** | `group`, `shape` | Grupos jerárquicos con `state` local, esquinas uniformes o independientes, rectángulo/círculo/arco/polígono/estrella y degradados vectoriales. |
| **Autenticación** | `password_input`, `password_submit`, `auth_feedback` | Campo seguro, formas personalizadas (`isPasswordShapesGroup`), icono automático de huella dactilar (`fingerprint.svg` / `fingerprint-off.svg` con lector activo y campo vacío), `$WRONG_PASS`, `$PAM_MSG`, `$FAILLOCK`, `$CAPSLOCK`, `$POWER_ACTION`. |
| **Multimedia (MPRIS)** | `media` (tarjeta), `media_art`, `media_title`, `media_artist`, `media_position`, `media_duration`, `media_prev`, `media_play_pause`, `media_next`, `media_shuffle`, `media_loop`, `media_lyrics` | Controles Bento modulares con iconos SVG súper-muestreados a 256×256 (`CrispSvgIcon`, sin pixelación al hacer zoom), color dinámico `mediaAccent`, letras sincronizadas LRC y ocultamiento inteligente sin multimedia. |
| **Energía** | `power_shutdown`, `power_reboot`, `power_suspend`, `power_logout`, `power_button` | Respeta `requirePowerAuth` en `lockscreen.conf`; si requiere contraseña o huella, muestra aviso contextual y confirma al autenticar. |
| **Sensores y Estado** | `weather_temp`, `weather_icon`, `battery`, `progress_widget`, `user_avatar`, `status_pill` | Barra o anillo radial vinculado a `mediaProgress`, `battery`, `cpuUsage`, `ramUsage`, `dayProgress`, `volume` o fórmula libre; píldora `status_pill` para Wi-Fi, Bluetooth, Batería, Grabación, Micrófono, No Molestar y distribución de teclado (`kbd`/`keyboard`). |
| **Notificaciones** | `notif_badge`, `notif_list`, `notif_icon` | Sincronización real de notificaciones **leídas y no leídas** vía puente IPC (`NotificationStore`), estado DND, privacidad y descarte deslizable o por botón X. |
| **Recorte IA** | `wallpaper_mask` | Máscara de profundidad por segmentación de primer plano con ajuste de grosor (`maskChoke`), difuminado de borde (`maskFeather`) e inversión. |

### Formas Personalizadas de Contraseña (`isPasswordShapesGroup`)
Marca cualquier grupo auxiliar como `isPasswordShapesGroup: true` (oculto fuera del editor, donde puedes diseñar glifos SVG/figuras usando transiciones `once(...)`), selecciona ese grupo en `password_input.glyphGroupId` y activa `useCustomShapes: true` para reemplazar los puntos tradicionales de contraseña.

---

<a id="es-efectos"></a>
## 4. Liquid Glass, Desenfoque Compartido y Recorte de Profundidad (`wallpaper_mask`)

- **Arquitectura de FBO Único por Pantalla:** Los widgets con `liquidGlassEnabled` o `blurEnabled` comparten una sola textura base (`ShaderEffectSource`) por superficie de monitor y se desactivan automáticamente cuando **Gamemode** está activo.
- **Parámetros de Liquid Glass:** `liquidBezel`, `liquidThickness`, `liquidIor`, `liquidDispersion`, `liquidFrost`, `liquidSaturation`, `liquidRim`, `liquidLightAngle`, `liquidTintAmount` (compatible con tintes sólidos y degradados).
- **Recorte de Profundidad (`wallpaper_mask`):**
  - Vincula cualquier elemento o grupo en `maskTargetIds`.
  - **`depthCutoutMode`:**
    - `normal`: Recorte estándar detrás del sujeto.
    - `limit_50` (**Umbral Inteligente de Oclusión**): Evalúa el porcentaje tapado (`depthCutoutThreshold`, 50% por defecto). En relojes y textos implementa **Smart Character Pass**, dejando delante del sujeto las cifras o letras despejadas mientras pasa detrás únicamente los caracteres cubiertos.

---

<a id="es-notificaciones"></a>
## 5. Notificaciones Dinámicas y Grupos Plantilla

- **Puente IPC Unificado:** Tanto el lockscreen real (`wl-session-lock`) como el editor (`QS_LOCK_EDIT=1`) leen las notificaciones directamente desde el proceso principal mediante `LockEnv` sin competir por el bus D-Bus `org.freedesktop.Notifications`, mostrando **notificaciones actuales (leídas y no leídas)**.
- **Grupos Plantilla (`isNotifTemplateGroup: true`):**
  Arma cualquier tarjeta visual con formas, textos, iconos y botones de cierre, y enlázala en `notif_list` usando `templateGroupId`.
  - Las variables `{notif.*}` permanecen literales durante el diseño y el grupo plantilla se oculta automáticamente al pulsar **Probar (`F8`)** o bloquear la sesión.
  - **Variables de Plantilla en Textos:** `{notif.app}` / `{notif.appName}`, `{notif.title}`, `{notif.content}` / `{notif.body}`, `{notif.time}`, `{notif.index}`, `{notif.urgency}`.
  - **Roles de Imagen (`notif_icon`):** `notifImageRole: "appIcon"` (icono de la aplicación) o `"image"` (miniatura/adjunto de la notificación).
  - **Privacidad (`privacyOverride`):** `inherit` (usa `notifPrivacyMode` global), `full`, `hide_body` o `count_only`.
  - **Descarte e Interacción:** Configura `dismissMode` (`"swipe"`, `"button"`, `"both"`), `swipeThreshold`, `flowDirection` (`"top_to_bottom"` | `"bottom_to_top"`), `stackEffect` (`"list"` | `"fade"` | `"scale"`) y asigna `actions.onTap: "notif('dismiss')"` o `"notif('clear_all')"` a botones plantilla (sujeto a `allowNotifDismissOnLock`).

---

<a id="es-expresiones"></a>
## 6. Motor de Expresiones V2, Resortes físicos, Funciones y Acciones

### Dónde Usar Expresiones
- **Sliders del Inspector (`[fx]`):** Haz clic sobre el valor numérico de cualquier `KitchenSinkSlider`, escribe la fórmula y pulsa `Enter`. Para volver a valor fijo, escribe un número o mueve el slider.
- **Campos de Color (`ColorExpressionInput`):** Acepta hex `#rrggbb`, claves de tema (`accent`, `text`, `surface`, `background`, `border`, `muted`, `color1..color15`, `mediaAccent`) o fórmulas (`mix`, `alpha`, `hover`, etc.).
- **Visibilidad Condicional (`visibleCondition`):** Fórmula booleana (ej. `"hasMedia && expanded"`) acompañada de fundidos `fadeInMs`, `fadeOutMs` y `fadeDelayMs`.
- **Textos Dinámicos (`custom_text`):** Combina texto literal, `$MACROS`, expresiones inline `{{ expr }}` y comandos permitidos `{cmd}`.

### Precedencia de Operadores
1. `()` Agrupación · 2. `!`, `+`, `-` Unarios · 3. `*`, `/`, `%` · 4. `+`, `-` · 5. `<`, `<=`, `>`, `>=` · 6. `==`, `!=` · 7. `&&` · 8. `||` · 9. `? :` Ternario. Notación científica soportada (`1e-3`).

### Resortes Físicos y Curvas
- `spring(tension=10, damping=0.65, mass=1, [epsilon])` — simulador físico de resorte amortiguado de 2º orden.
- **Presets:** `springsmooth`, `springsoft`, `spring`, `springsnappy`, `springbouncy`.
- `anim(condiciónOVariable, [motion], [delayMs])` — genera señal suave `0.0 → 1.0`.
- `morph(condiciónOVariable, desde, hasta, [motion], [delayMs])` — interpola directamente entre dos valores con resorte o easing.
- `follow(expresión, [motion])` — token raíz para seguir cualquier expresión continuamente con amortiguación física.
- **Curvas Bézier y Easing:** `material` / `standard`, `decelerate` / `emphasized`, `accelerate`, `linear`, `inQuad`, `outQuad`, `inOutQuad`, `inCubic`, `outCubic`, `inOutCubic`, `inBack`, `outBack`, `inBounce`, `outBounce` o `bezier(x1, y1, x2, y2)`.

### Catálogo de Funciones
| Categoría | Funciones |
| :--- | :--- |
| **Condicional / Texto** | `when(cond, t, f, [ms], [ease])`, `if(...)`, `whenText(cond, t, [f])`, `join(sep, a, b, ...)`, `firstNonEmpty(a, b, ...)`, `plural(n, singular, pluralText)` |
| **Matemáticas y Ondas** | `clamp`, `lerp`, `map`, `remapClamp`, `step`, `smoothstep`, `smooth`, `mod`, `pow`, `sqrt`, `floor`, `ceil`, `round`, `abs`, `sign`, `min`, `max`, `sin`, `cos`, `saw`, `triangle`, `pingpong`, `stagger`, `ease` |
| **Estado y Referencias** | `state('var')`, `prop('alias', 'width'\|'height'\|...)` |
| **Color** | `mix(colA, colB, t)`, `alpha(col, a)`, `lighten(col, amt)`, `darken(col, amt)` |
| **Cinemática y Reloj** | `timeSecond([smooth])`, `timeMinute([smooth])`, `timeHour([smooth])`, `timeHour24([smooth])`, `spin(deg/s)`, `pulse(min, max, [p], [ease])`, `osc(min, max, [p], [ease])`, `wiggle(freq, amp)`, `add(step, sec)`, `random(min, max, [sec])` |
| **Tokens Raíz Interactivos** *(1 por propiedad)* | `once(desde, hasta, [ms], [delay], [ease])` / `intro(...)`, `hover(reposo, encima, [ms], [ease])`, `press(reposo, pulsado, [ms])`, `toggle(a, b, [ms], [ease])`, `cycle(v1, v2, ...)`, `stepToggle(paso, [max])` |

### Hitbox y Acciones (`LockActions`)
Eventos: `onTap`, `onTapOutside`, `onHoverEnter`, `onHoverExit`. Propiedades de hitbox: `enabled`, `mode` (`"rect"` | `"circle"`), `cursor`, `consume`, `enabledWhen`.

| Acción | Descripción |
| :--- | :--- |
| `set(var, val)` / `flip(var)` / `inc(var, [delta])` | Modifica variables de estado del grupo o raíz `@` |
| `cyclestate(var, v1, v2, ...)` / `reset([scope])` | Rota estados discretos o reinicia el alcance |
| `delay(ms, acción)` / `cancel()` | Programa o cancela acciones diferidas |
| `media("play_pause" \| "next" \| "prev" \| "shuffle" \| "loop")` | Controla el reproductor MPRIS activo |
| `fire(alias, "onTap")` | Dispara un evento hacia otro elemento por su `alias` |
| `kblayout("next" \| "prev" \| índice)` | Cambia la distribución de teclado XKB en Hyprland |
| `notif("dismiss" \| "clear_all")` | Descarta una notificación o limpia todas (si `allowNotifDismissOnLock` lo permite) |

---

<a id="es-contexto"></a>
## 7. Variables de Contexto, Espectro de Audio (`cava`), Sensores de Hardware y Macros

### Variables Reactivas (`LockEnv`)
- **Multimedia:** `hasMedia`, `isPlaying` / `isAudioPlaying`, `hasCover`, `mediaProgress`, `mediaPosition`, `mediaLength`, `isShuffle`, `isLoop`, `canNext`, `canPrev`, `mediaAccent`.
- **Audio Reactivo bajo Demanda (Cero CPU en Reposo):** Se activa solo si `lockActive && isAudioPlaying && !gamemodeActive` y existe al menos un widget o fórmula que lo lea:
  - `audioPeak`: Nivel maestro Pipewire (`0.0..1.0`).
  - `audioBand(banda, [min=0], [max=1])`: Banda `0..15` (sub-graves → agudos) con `cava` o síntesis armónica de respaldo. Ej. barra de ecualizador: `audioBand(0, 10, 140)`.
  - `audioBands`: Arreglo completo de las 16 bandas normalizadas.
- **Sensores de Hardware y Red (bajo Demanda):**
  - `cpuUsage`, `ramUsage`, `cpuTemp`, `gpuTemp`, `netDownKbps`, `netUpKbps`, `isWifiConnected`, `wifiSignal`, `wifiSsid`, `isVpnActive`, `uptimeText`.
- **Sistema y Notificaciones:** `battery` (`batteryLevel`), `hasBattery`, `isCharging`, `volume`, `isMuted`, `isRecording`, `isMicActive`, `notifCount`, `notifUnreadCount`, `isDnd`, `isNight`, `dayProgress`, `weatherTemp`.
- **Autenticación y Teclado:** `passwordLength`, `isTypingPassword`, `authState` (`"idle" | "typing" | "checking" | "fail"`), `isWrongPassword`, `isCapsLock`, `hasPendingPowerAction`, `fingerprintAvailable`, `fingerprintScanning`, `fingerprintState`, `keyboardLayout`, `keyboardLayoutFull`.
- **Tiempo e Interacción:** `t`, `hour`, `minute`, `second`, `isHovered`, `isPressed`, `baseValue`.
- **Contexto por Superficie / Monitor:** `surfaceW` / `screenW`, `surfaceH` / `screenH`, `aspectRatio`, `isPortrait` (`0 | 1`), `isFocusedScreen` (`0 | 1`), `monitorScale`, `displayScale`.

### Macros Seguros (`$MACRO`) y Comandos `{cmd}`
- **Identidad y Hardware:** `$USERNAME`, `$USER`, `$HOSTNAME`, `$HOST`, `$DISTRO`, `$KERNEL`, `$UPTIME`, `$CPU`, `$RAM`, `$CPU_TEMP`, `$GPU_TEMP`, `$NET_DOWN`, `$NET_UP`, `$WIFI_SSID`
- **Fecha, Clima, Media y Notifs:** `$DATETIME`, `$DATE`, `$DAY`, `$MONTH`, `$YEAR`, `$CITY`, `$WEATHER_TEMP`, `$TEMP_FEELS`, `$WEATHER_DESC`, `$TRACK`, `$ARTIST`, `$ALBUM`, `$LYRIC`, `$BATTERY`, `$NOTIFS`
- **Autenticación / Teclado:** `$WRONG_PASS`, `$CAPSLOCK`, `$PAM_MSG`, `$FAILLOCK`, `$POWER_ACTION`, `$FINGERPRINT`, `$KB_LAYOUT`, `$KB_LAYOUT_FULL`
- **Comandos `{cmd}`:** Ejecución directa sin `/bin/sh` limitada a la whitelist (`date`, `uptime`, `uname`, `whoami`, `hostname`, `echo`, `printf`, `free`, `df`, `sensors`, `playerctl status|metadata|position`, y `cat` exclusivamente sobre `/sys/class/power_supply/`, `/sys/class/thermal/`, `/proc/loadavg`, `/proc/uptime`, `/proc/meminfo`). Todo operador de shell (`|`, `;`, `&&`, `` ` ``, `$()`, `>`, `<`) es bloqueado.

---

<a id="es-recetas"></a>
## 8. Recetas Prácticas: Reproductor Bento Expandible y Reloj Analógico

### A. Reproductor Bento Expandible (`group_media_b3` en `default.json` / `default_liquidglass.json`)
- **Ancla del grupo:** `positionMode: "anchor"`, `anchorX: 0`, `anchorY: 1`, `anchorOffsetX: 264`, `anchorOffsetY: -38`, `state: { "expanded": 0 }`.
- **Fondo interactivo:** `"hitbox": { "enabled": true, "mode": "rect", "cursor": "pointer", "consume": true, "enabledWhen": "hasMedia" }`, `"actions": { "onTap": "flip(expanded)", "onTapOutside": "set(expanded, 0)", "onHoverExit": "delay(5000, set(expanded, 0))", "onHoverEnter": "cancel()" }`, junto con:
  ```json
  "expressions": {
    "width": "morph(expanded, 340, 340, springsmooth)",
    "height": "morph(expanded, 54, 192, springsmooth)",
    "groupOffsetY": "morph(expanded, 0, -69, springsmooth)",
    "radiusUniform": "morph(expanded, 20, 18, springsmooth)",
    "hitboxWidth": "morph(expanded, 210, 340, springsmooth)",
    "hitboxOffsetX": "morph(expanded, -65, 0, springsmooth)"
  }
  ```
- **Barra de progreso anclada a la izquierda:**
  ```json
  "expressions": {
    "width": "304 * mediaProgress",
    "groupOffsetX": "-152 + (304 * mediaProgress) / 2",
    "groupOffsetY": "morph(expanded, 0, -52, springsmooth)",
    "elementOpacity": "morph(expanded, 0.0, 1.0, springsmooth)"
  }
  ```

### B. Reloj Analógico con Pivote en la Base (`pivotY: 1.0`)
1. Centra cada aguja sobre la esfera (`groupOffsetX: 0, groupOffsetY: 0`).
2. En **Pivote (Ancla)** pulsa la casilla inferior-central de la cuadrícula 3×3 (`pivotX: 0.5, pivotY: 1.0`, o `0.85` en el segundero con contrapeso) activando **Bloquear posición visual**.
3. Asigna rotación: Horario `timeHour(true)`, Minutero `timeMinute(true)`, Segundero suave `timeSecond(true)` o discreto 1 Hz `timeSecond(false)`.
4. Prueba distintas horas con los sliders de `hour`, `minute` y `second` en **Simulador de Estado (`F8`)**.
