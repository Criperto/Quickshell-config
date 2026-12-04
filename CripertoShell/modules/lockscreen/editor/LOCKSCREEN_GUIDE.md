# CripertoShell Lockscreen V2 — Authoring Skill, Architecture & Complete Reference (EN & ES)

> **Language / Idioma:**
> - [**English Guide (Full Reference & Preset Creation Skill)**](#english-guide)
> - [**Guía Completa en Español (Referencia y Skill para Crear Presets)**](#guía-en-español)

---

<a id="english-guide"></a>
# English Guide — Lockscreen V2 Preset Authoring Skill & Reference

## Table of Contents (EN)
1. [How Presets, Hot-Reload & Files Work](#en-files)
2. [How Automatic & HiDPI Scaling Works (No Expressions Required)](#en-scaling)
3. [Preset Authoring Skill — Creating a Preset from Zero (`schemaVersion: 2`)](#en-skill)
4. [Complete Widget Catalog (All 34 Known Types) & Type Fields](#en-widgets)
5. [Visual Effects: Liquid Glass, Frosted Blur & Depth Cutout (`wallpaper_mask`)](#en-effects)
6. [Dynamic Notifications & Template Groups](#en-notifications)
7. [Expression Engine V2, Springs, Functions, Hitbox & Actions](#en-expressions)
8. [Context Variables, `cava` Audio, HW Sensors, `$MACROS` & `{cmd}` Allowlist](#en-context)
9. [Copy-Ready Patterns & Recipes](#en-recipes)
10. [Visual Editor Overview & Keyboard Shortcuts](#en-editor)

---

<a id="en-files"></a>
## 1. How Presets, Hot-Reload & Files Work

### Storage Locations & Resolution Order
- **Built-in presets (read-only repo assets):**
  `CripertoShell/modules/lockscreen/presets/`
  - `default.json` — Moderno (Por defecto)
  - `default_liquidglass.json` — Liquid Glass
  - `default_classic.json` — Clásico
- **User presets & active runtime state:**
  `$XDG_CONFIG_HOME/cripertoshell/presets/lockscreens/` (default `~/.config/cripertoshell/presets/lockscreens/`)
  - `<name>.json` — User-created / cloned / edited presets
  - `active.json` — Symlink pointing to the active preset JSON read by `LockscreenState.qml`
  - `~/.config/cripertoshell/lockscreen.conf` — Active preset name and runtime lockscreen settings
  - `$XDG_CACHE_HOME/cripertoshell/lockscreen_autosave.json` — Editor 30s crash-recovery autosave

### Preset Naming Rules (`PresetSanitizer.js`)
- Allowed pattern: `/^[A-Za-z0-9_\-áéíóúÁÉÍÓÚñÑüÜ]{1,64}$/`
- Disallowed: spaces, `/`, `\`, `..`, leading `.` or `-`, or names longer than 64 chars.
- Reserved names (cannot overwrite directly as custom presets): `default`, `default_liquidglass`, `default_classic`, `active`.
- If a user edits a built-in preset and saves without renaming, the editor auto-clones it as a new editable custom preset (`PresetManager.qml`) while leaving built-in `.json` files intact.

### Live Hot-Reload vs Shell Reload
- **Editing preset `.json` files:** `LockscreenState.qml` enables `watchChanges: true` on `active.json` and the loaded preset `FileView`. Saving or editing a preset `.json` file reloads automatically (hot-reload) **without running `qs-reload`**.
- **Editing `.qml` / `.js` engine or editor files:** Requires `qs-reload` (or restarting Quickshell) and running `quickshell-qmllint --root CripertoShell <file.qml>`.

---

<a id="en-scaling"></a>
## 2. How Automatic & HiDPI Scaling Works (No Expressions Required)

**Short answer:** Widgets grow and shrink across resolutions and compositor scales **automatically in QML/JS engine code** (`LockGeometry.js` + `WidgetWrapper.qml`), **not** via per-widget expressions. Authors design once on a canonical `1920 × 1080` (`1.0×`) canvas (`refWidth: 1920`, `refHeight: 1080`) and simply enable `responsiveScale: true` and `scaleMode: "fitMin"`.

### How `effectiveMonitorScale` Is Calculated (`LockGeometry.js`)
1. **Why naive `screenWidth / refWidth` fails on Wayland HiDPI:**
   On Wayland / Hyprland, Qt reports `screen.width` (`screenW`) and `screen.height` (`screenH`) in **compositor logical pixels**, already divided by the monitor's `scale` (`physicalPx / displayScale`). For example, on a `2560×1080` monitor at `1.60×` Hyprland scale, Qt receives `1600×675` logical px. Dividing logical width/height directly by `1920×1080` would cancel out the `1.60×` scale and leave widgets visually tiny/unchanged!
2. **How `LockGeometry.js` preserves fractional & HiDPI compositor scale:**
   - `resolveScreenDisplayScale(sc, hMon)` reads Hyprland's real fractional `scale` from `HyprlandMonitor.scale` (fallback `ShellScreen.devicePixelRatio`, clamped to `[0.5, 3.0]`). In the Editor viewport simulator (`BottomHintBar`), `resolveDisplayScaleFromState` reads `previewScale`.
   - `getScreenScaleFactors(sw, sh, refW, refH, dpr)` converts back to physical pixels (`physW = sw * dpr`, `physH = sh * dpr`):
     ```text
     sx = physW / refW
     sy = physH / refH
     rawFit = min(sx, sy)
     ```
   - **Logical anti-clipping cap when `dpr > 1.001`:**
     At high compositor scales, widgets must enlarge visually without overflowing the smaller logical viewport:
     ```text
     safeW = sw / (0.60 * refW)
     safeH = sh / (0.52 * refH)
     safeFit = min(safeW, safeH)
     fitMin = min(rawFit, safeFit)
     height = min(sy, safeH)
     width  = min(sx, safeW)
     ```
   - Example: on `2560×1080` (`1600×675` at `1.60×`), `rawFit = 1.0` (`min(2560/1920, 1080/1080)`) and `safeFit = min(1.388, 1.2019) = 1.2019`, so `fitMin = 1.0` logical (`+60%` visual size on screen compared to `1.00×` where `1080 * 1.0` = 1080px vs `1.60×` physical!). On `3440×1440` (`2150×900` at `1.60×`), `fitMin = 1.3333` logical (`1440 / 1080`), also giving exact `+60%` visual growth.
3. **What gets scaled automatically by `effectiveMonitorScale`:**
   - Dimensions (`baseWidth`, `baseHeight`, explicit `hitbox.width`/`height`/`padding`)
   - Font sizes (`baseFontSize`) and `letterSpacing`
   - Group & anchor offsets (`groupOffsetX`, `groupOffsetY`, `anchorOffsetX`, `anchorOffsetY`, `hitbox.offsetX`/`offsetY`)
   - Border widths (`strokeWidth`), corner radii (`radiusUniform`, `radiusTopLeft..BottomLeft`), shadow offsets (`shadowOffsetX`/`Y`), and Liquid Glass thickness/bezel (`liquidBezel`, `liquidThickness`).
4. **Group Inheritance:**
   If a child widget has a `groupId` (including nested groups up to 64 hops), `LockGeometry.getEffectiveMonitorScale` walks up to the **root ancestor group** and uses that root group's `responsiveScale` and `scaleMode`!

### `scaleMode` Options
| Value | Formula (`dpr <= 1`) | When `dpr > 1.001` | Best For |
| :--- | :--- | :--- | :--- |
| `"fitMin"` *(default)* | `min(sx, sy)` | `min(rawFit, safeFit)` | General cards, clocks, UI blocks across 16:9, 16:10, 21:9, and portrait |
| `"height"` | `sy` | `min(sy, safeH)` | Height-bound bars / clocks matching vertical rhythm |
| `"width"` | `sx` | `min(sx, safeW)` | Full-width horizontal dividers / bars |
| `"none"` | `1.0` | `1.0` | Fixed 1:1 logical pixels |

### Positioning Modes (`positionMode` on Top-Level Items & Root Groups)
1. **`"ratio"` (Percentage):**
   `posX = posX_ratio * screenWidth`, `posY = posY_ratio * screenHeight`.
   Best for center-focal or wallpaper-relative artwork (`posX_ratio: 0.5, posY_ratio: 0.5`).
2. **`"anchor"` (Edge / Corner Grid — 3×3):**
   `posX = anchorX * screenWidth + anchorOffsetX * effectiveMonitorScale`
   `posY = anchorY * screenHeight + anchorOffsetY * effectiveMonitorScale`
   Where `anchorX, anchorY ∈ {0.0, 0.5, 1.0}`:
   - Top-Center clock: `(0.5, 0.0)`, positive `anchorOffsetY` (e.g. `136`)
   - Bottom-Center password pill: `(0.5, 1.0)`, negative `anchorOffsetY` (e.g. `-46`)
   - Bottom-Left media card: `(0.0, 1.0)`, `(+anchorOffsetX, -anchorOffsetY)`
   - Bottom-Right power dock: `(1.0, 1.0)`, `(-anchorOffsetX, -anchorOffsetY)`
   - Dead Center card (Classic): `(0.5, 0.5)` with `anchorOffsetX: 0, anchorOffsetY: -48`.

### Golden Rule of Units in Expressions
- `WidgetWrapper` automatically multiplies `width`, `height`, `baseWidth`, `baseHeight`, `baseFontSize`, `groupOffsetX`, `groupOffsetY`, `anchorOffsetX`, `anchorOffsetY`, `hitboxWidth`, `hitboxHeight`, `hitboxOffsetX`, `hitboxOffsetY`, and `radiusUniform` by `effectiveMonitorScale`.
- **Therefore:** write all numbers inside expressions in **unscaled `1920×1080 @ 1.0×` reference units**!
- **Exception:** Context variables `screenW`/`surfaceW` and `screenH`/`surfaceH`, as well as `prop(alias, 'width' | 'height' | 'contentWidth' | 'contentHeight')`, are returned in **compositor logical pixels** (already scaled). If you clamp or compute reference offsets from `screenW`/`screenH` or `prop(...)`, divide by `max(0.01, monitorScale)`:
  ```text
  clamp(screenH / max(0.01, monitorScale) - 56, 460, 810)
  ```
  (Used in `default_classic.json` so an expanded media card fills the viewport on 1080p, Ultrawide, and `1.60×` HiDPI without overflowing!)

---

<a id="en-skill"></a>
## 3. Preset Authoring Skill — Creating a Preset from Zero (`schemaVersion: 2`)

Use this specification as a self-contained skill whenever creating or modifying a Lockscreen preset JSON from scratch (human or AI).

### Step 1: Root JSON Skeleton
Every V2 preset JSON **must** have:
```json
{
  "schemaVersion": 2,
  "refWidth": 1920,
  "refHeight": 1080,
  "name": "my_custom_preset",
  "state": {
    "expanded": 0
  },
  "meta": {},
  "objects": []
}
```
- `state` (optional): Root global reactive state (`scopeId = "@"`), reset cleanly when loaded.
- `meta` (optional): Freeform preset metadata (`description`, `author`, etc.).
- `objects`: Flat ordered array (`zIndex` controls stacking; items with higher `zIndex` render on top).

### Step 2: Common Object Base Fields (`ObjectFactory.js` & `PresetSanitizer.js`)
Every entry in `objects` needs a unique `id` and valid `type`, plus any overrides of these fields:

| Category | Fields & Defaults / Allowed Bounds (`PresetSanitizer`) |
| :--- | :--- |
| **Identity & Hierarchy** | `id` (non-empty unique string), `type` (see §4), `name` (display label), `alias` (symbolic ID for `prop()` / `fire()`), `zIndex` (int), `visible` (`true`), `locked` (`false`), `groupId` (`null` or `""` or parent group `id`), `childrenIds` (`[]` on leaves, ordered child IDs on groups), `collapsed` (`false`) |
| **Responsive & Screen** | `targetScreen` (`"all"`, `"primary"`, `"secondary"`, `"portrait"`, `"landscape"`, output name), `targetScreenDesc` (`""`), `focusMode` (`"always"`, `"focused_only"`, `"ambient_only"`), `responsiveScale` (`true`), `scaleMode` (`"fitMin"`), `positionMode` (`"ratio"` \| `"anchor"`), `anchorX` (`0..1`), `anchorY` (`0..1`), `anchorOffsetX`, `anchorOffsetY`, `posX_ratio` (`-2..3`), `posY_ratio` (`-2..3`), `groupOffsetX` (`0`), `groupOffsetY` (`0`) |
| **Geometry & Transform** | `baseWidth` (`2..8000`), `baseHeight` (`2..8000`), `scaleX` (`0.01..25`), `scaleY` (`0.01..25`), `uniformScale` (`0.01..25`), `rotation` (`-3600..3600`), `pivotX` (`0.5`), `pivotY` (`0.5`), `perspectiveX` (`0`), `perspectiveY` (`0`), `perspectiveDistance` (`800`), `elementOpacity` (`0..1`), `parallaxFollow` (`false`), `parallaxFactor` (`1`) |
| **Color & Gradient** | `textColorChoice` (see semantic keys below), `isCustomColor` (`false`), `customHex`, `customHue`, `customSat`, `customVal`, `fillAlpha` (`0..1`), `gradient` (see schema below) |
| **Stroke** | `strokeEnabled` (`false`), `strokeWidth` (`0..100`), `strokeColorChoice`, `isCustomStrokeColor`, `customStrokeHex`, `customStrokeHue`, `customStrokeSat`, `customStrokeVal`, `strokeGradient` |
| **Shadow** | `shadowEnabled` (`false`), `shadowOffsetX`, `shadowOffsetY`, `shadowBlur`, `shadowColorChoice`, `isCustomShadowColor`, `customShadowHex`, `customShadowHue`, `customShadowSat`, `customShadowVal`, `customShadowAlpha` (`0..1`) |
| **Blur & Liquid Glass** | `blurEnabled` (`false`), `blurAmount` (`0..1`), `blurMax` (`0..128`), `glassTintOpacity` (`0.35`), `liquidGlassEnabled` (`false`), `liquidBezel`, `liquidThickness`, `liquidIor`, `liquidDispersion`, `liquidFrost`, `liquidSaturation`, `liquidRim`, `liquidLightAngle`, `liquidTintAmount` |
| **Masking** | `isMask` (`false`), `isMaskGroup` (`false`), `maskMode` (`"cutout"`), `maskTargetId` (`null`), `maskTargetIds` (`[]`), `maskCollapsed` (`false`), `depthCutoutMode` (`"normal"` \| `"limit_50"`), `depthCutoutThreshold` (`50`), `maskModelName` (`"birefnet-general"`), `invertMask` (`false`), `maskChoke` (`1.5`), `maskFeather` (`0`) |
| **Interactivity & Motion** | `visibleCondition` (`""`), `fadeInMs` (`150`), `fadeOutMs` (`150`), `fadeDelayMs` (`0`), `expressions` (`{}`), `hitbox` (`{}`), `actions` (`{}`), `state` (`{}` — group local scope) |

### Step 3: Semantic Color Keys (`ColorUtils.qml`) & Gradient Schema (`LockGradientUtils.qml`)
- **`textColorChoice` / `strokeColorChoice` / `shadowColorChoice` valid keys:**
  `accent`, `mediaAccent`, `text`, `muted`, `subtext`, `background`, `surface`, `border`, `warning`, `danger`, `success`, `white`, `black`, `color0`..`color15`.
- **Gradient object schema (`gradient` or `strokeGradient`):**
  ```json
  "gradient": {
    "enabled": true,
    "type": "linear",
    "p0x": 0.5, "p0y": 0.0,
    "p1x": 0.5, "p1y": 1.0,
    "p2x": 1.0, "p2y": 0.0,
    "stops": [
      { "pos": 0.0, "colorChoice": "accent", "isCustom": false, "hex": "#3b82f6", "alpha": 1.0 },
      { "pos": 1.0, "colorChoice": "color4", "isCustom": false, "hex": "#a855f7", "alpha": 1.0 }
    ]
  }
  ```
  Supported `type`: `"linear"`, `"radial"`, `"angular"`, `"diamond"`.

### Step 4: Critical Group & Nested-Group Contract
1. **Bidirectional sync:** Every child must set `"groupId": "<parent_id>"` **and** its parent group must list `"<child_id>"` in `"childrenIds"`. No cycles!
2. **Group dimensions:** Always set both `baseWidth`/`baseHeight` and `groupWidth`/`groupHeight` on every `group` object.
3. **Important — Groups vs Leaf Expressions:** `LockGeometry.getGroupWorldPos()` computes nested group world positions from the group's static `groupOffsetX`/`groupOffsetY`/`anchorOffset*`/`rotation`/`scale*`. Dynamic `expressions` (`LockPropertyDriver`) run on **rendered leaf widgets** (and `group.state` variables propagate down cleanly as `scopeId`). Therefore, put animated `expressions` (`groupOffsetX`, `groupOffsetY`, `width`, `height`, `elementOpacity`, `fillColor`, etc.) on the **leaf widgets inside the group**, not on `"type": "group"` objects themselves!
4. **Hierarchy opacity:** Any static `elementOpacity` set on ancestor groups multiplies down to descendants in `LockscreenObjectsLayer.qml`.

### Step 5: Shape Geometry Fields (`shapeType`)
- `"rectangle"`: uses `radiusUniform`, or `radiusIndependent: true` + `radiusTopLeft`, `radiusTopRight`, `radiusBottomRight`, `radiusBottomLeft`.
- `"circle"`: full circle, donut (`circleRatio > 0`, `0..0.95`), or arc (`circleStart`, `circleSweep` in degrees).
- `"triangle"` / `"polygon"`: `polygonSides` (`3..N`), corner rounding `polygonRadius` (mapped via `radiusUniform`/polygon rounding).
- `"star"`: `starPoints` (`3..N`), `starRatio` (inner/outer radius, default `0.382`), vertex rounding `starRadius`.

### Step 6: Verification Checklist Before Shipping a Preset
1. Validate JSON syntax (`python3 -B -m json.tool`) and confirm unique `id`s, valid `type`s (`KNOWN_TYPES`), no broken `groupId`/`childrenIds` links, and no forbidden `PRESET` naming chars.
2. Check **no `second` expression on non-animated static cards** unless intentionally needed (expressions referencing `second` wake once/sec!). Avoid creating idle CPU work.
3. Check **viewport & HiDPI scaling** in the Editor's **Viewport Simulator (`BottomHintBar`)** across `1080p`, `1680×1050`, `2560×1080 @ 1.0×` & `1.6×`, `3440×1440 @ 1.0×` & `1.6×`, and `1080×1920` Portrait: verify zero clipping, centered rows, and clean margins.
4. Test interactive password input, wrong-password shake/feedback, expanded media card (`hasMedia`), caps-lock, and multi-monitor focus switching via **State Simulator (`F8`)**.

---

<a id="en-widgets"></a>
## 4. Complete Widget Catalog (All 34 Known Types) & Type Fields

### Structure & Masking
| `type` | Default Size | Purpose & Specific Fields |
| :--- | :--- | :--- |
| `group` | `320×130` | Container (`groupWidth`, `groupHeight`, `childrenIds`, `state: {}`, optional `isPasswordShapesGroup`, `isNotifTemplateGroup`, `isMaskGroup`) |
| `shape` | `240×160` | Vector geometry (`shapeType`, radii/arc/polygon/star, fills, gradients, blur, liquid glass, hitbox/actions) |
| `wallpaper_mask` | `360×200` | AI foreground cutout mask (`isMask: true`, `maskTargetIds`, `maskModelName`, `invertMask`, `maskChoke`, `maskFeather`) |

### Time, Date & Text
| `type` | Default Size | Specific Fields & Formats |
| :--- | :--- | :--- |
| `clock` | `320×130` | `timeFormat`: `0` (`hh:mm`), `1` (`hh:mm:ss`), `2` (`hh:mm AP`), `3` (`hh`), `4` (`mm`), `5` (`ss`), `6` (`hh\nmm`), `7` (H tens), `8` (H units), `9` (M tens), `10` (M units). Auto-sizes tightly to text width! |
| `date` | `280×40` | `dateFormat`: `0` (Long localized, e.g. `Monday, Aug 31`), `1` (`DD/MM/YYYY`), `2` (`Month D, YYYY`). Note: `date` uses viewport-constrained sizing (`baseWidth` box with marquee if overflowed); set `textAlign: "left" \| "center" \| "right"`. |
| `custom_text` | `280×50` | `customContent` supporting literal text, `$MACROS`, inline `{{ expr }}`, and `{whitelisted cmd}`. |
| **Typography shared** | — | `fontChoice`: `0` (Display), `1` (UI sans), `2` (Rounded), `3` (`monospace`), or `useSystemFont: true` + `customFontFamily`; `fontWeight` (`100..900`), `fontItalic`, `baseFontSize`, `letterSpacing`, `textAlign` (`"left" \| "center" \| "right" \| "justify"`), `depthCutoutMode` (`"normal" \| "limit_50"`), `depthCutoutThreshold` (`50`). |

### Authentication & Power
| `type` | Default Size | Purpose & Specific Fields |
| :--- | :--- | :--- |
| `password_input` | `280×44` | Interactive field (`baseFontSize: 20`, `letterSpacing: 3`, `shakeOnFail: true`, `useCustomShapes`, `glyphGroupId`, `glyphDistribution`: `"cycle" \| "random"`, `glyphSize`, `glyphSpacing`). Add a `shape` behind it for custom capsule styling (`shape` background + transparent `password_input` fill). |
| `password_submit` | `44×44` | `iconName` (default `"send.svg"`), `autoFingerprintIcon` (`true` -> swaps to `fingerprint.svg`/`fingerprint-off.svg` when empty & HW ready), `hoverPressEffects`. |
| `auth_feedback` | `320×40` | Shows wrong password / PAM / faillock / pending power / Caps Lock. Leave `customContent` empty for automatic priority, or compose with `$WRONG_PASS`, `$CAPSLOCK`, `$PAM_MSG`, `$FAILLOCK`, `$POWER_ACTION`, `$FINGERPRINT`. Supports `previewState`: `"fail" \| "caps" \| "action" \| "pam" \| "fingerprint"`, plus `wrongPasswordColor`, `capsLockColor`, `actionRequiredColor`, and `*Text` overrides. |
| `power_shutdown`, `power_reboot`, `power_suspend`, `power_logout`, `power_button` | `44×44` | Triggers lock power actions (respecting `requirePowerAuth`). `powerAction`: `"shutdown" \| "reboot" \| "suspend" \| "logout"`, `iconName`, `hoverPressEffects`. |

### Modular Bento Media Widgets (MPRIS) & Lyrics
| `type` | Default Size | Specific Fields & Behavior |
| :--- | :--- | :--- |
| `media` | `380×130` | All-in-one legacy player card |
| `media_art` | `160×160` | Album cover (`hideWhenNoCover`, `hideWhenNoMedia`, `coverPlaceholderColor`, `isCustomCoverColor`, rounded corners/stroke/gradients/liquid glass) |
| `media_title` / `media_artist` | `260×32` / `220×26` | Auto-marquee viewport-constrained track info (`hideWhenNoMedia`) |
| `media_position` / `media_duration` | `60×24` | Formatted `mm:ss` timestamps |
| `media_lyrics` | `320×42` | Synced LRC active lyric line (`hideWhenNoMedia`) |
| `media_prev`, `media_play_pause`, `media_next`, `media_shuffle`, `media_loop`, `media_button` | `44×44` | `CrispSvgIcon` controls (`iconName`, `mediaAction`: `"play_pause" \| "next" \| "prev" \| "shuffle" \| "loop"`, `hoverPressEffects`). Use dynamic play/pause & loop state automatically. |

### Sensors, Status, Notifications & Custom Glyphs
| `type` | Default Size | Specific Fields |
| :--- | :--- | :--- |
| `weather_temp` / `weather_icon` | `80×40` / `36×36` | Current weather temperature & SVG condition icon |
| `battery` | `190×64` | Built-in battery indicator (`showPercentage`, etc.) |
| `progress_widget` | `220×22` | `progressStyle`: `"bar" \| "ring"`, `progressSource`: `"mediaProgress" \| "battery" \| "cpuUsage" \| "ramUsage" \| "dayProgress" \| "volume" \| "custom"`, `progressThickness` (`2..40`), `progressShowLabel` (`bool`) |
| `user_avatar` | `88×88` | Circular/rounded user profile picture (`strokeEnabled: true` by default) |
| `status_pill` | `136×32` | `statusKind`: `"wifi" \| "bluetooth" \| "battery" \| "recording" \| "mic" \| "dnd" \| "kbd"` |
| `notif_badge` | `72×34` | Unread/total notification counter (`hideWhenEmpty`) |
| `notif_list` | `360×340` | Live synced notification stack (`templateGroupId`, `flowDirection`: `"top_to_bottom" \| "bottom_to_top" \| "left_to_right" \| "right_to_left"`, `cardSpacing`, `maxItems`, `stackEffect`: `"list" \| "cascade"`, `dismissMode`: `"swipe" \| "button" \| "both" \| "none"`, `swipeThreshold`: `0.1..0.85`, `privacyOverride`: `"inherit" \| "full" \| "hide_body" \| "count_only"`, `hideWhenEmpty`) |
| `notif_icon` | `42×42` | Used inside notification templates: `notifImageRole`: `"appIcon" \| "image"` |

---

<a id="en-effects"></a>
## 5. Visual Effects: Liquid Glass, Frosted Blur & Depth Cutout (`wallpaper_mask`)

- **Shared FBO Architecture:** All `LockLiquidGlass` and Frosted Blur widgets share a single screen-level `ShaderEffectSource` per lockscreen surface (`sharedWallpaperGlassSource` / `sharedBlurredWallpaperSource`) and automatically bypass heavy shader passes when **Gamemode** is active.
- **Liquid Glass Parameters:** `liquidBezel`, `liquidThickness`, `liquidIor`, `liquidDispersion`, `liquidFrost`, `liquidSaturation`, `liquidRim`, `liquidLightAngle`, `liquidTintAmount` (works with both flat `textColorChoice` and `gradient`).
- **Frosted Blur:** `blurEnabled`, `blurAmount` (`0..1`), `blurMax` (`0..128`), `glassTintOpacity` (`0..1`).
- **Depth Cutout (`wallpaper_mask`):**
  - Target widgets or groups in `maskTargetIds`.
  - **`depthCutoutMode`:** `"normal"` (standard subject occlusion) or `"limit_50"` (**Smart Character Pass**: measures pixel occlusion against `depthCutoutThreshold` (default `50%`) per character/glyph on clocks and text so clear digits stay in front while overlapped digits tuck cleanly behind the foreground!).

---

<a id="en-notifications"></a>
## 6. Dynamic Notifications & Template Groups

- **IPC Bridge (`LockEnv`):** Both `wl-session-lock` and editor preview (`QS_LOCK_EDIT=1`) synchronize active read + unread notifications directly from the main `NotificationStore` without stealing D-Bus ownership.
- **Custom Card Templates (`isNotifTemplateGroup: true`):**
  1. Build a `group` (typically placed off-canvas at `posY_ratio: -0.15` so it does not clutter live lock) with `isNotifTemplateGroup: true` and child shapes/texts/icons.
  2. Link `notif_list.templateGroupId` to that group's `id`.
  3. Supported text placeholders inside `custom_text` template children: `{notif.app}`, `{notif.appName}`, `{notif.title}`, `{notif.content}`, `{notif.body}`, `{notif.time}`, `{notif.index}`, `{notif.urgency}`.
  4. Image placeholders: `notif_icon` with `notifImageRole: "appIcon"` or `"image"`.
  5. Dismiss actions inside template children: `"actions": { "onTap": "notif('dismiss')" }` or `"notif('clear_all')"` (governed by `allowNotifDismissOnLock`).

---

<a id="en-expressions"></a>
## 7. Expression Engine V2, Springs, Functions, Hitbox & Actions

### Operator Precedence & Syntax
1. `()` Grouping · 2. `!`, `+`, `-` Unary · 3. `*`, `/`, `%` · 4. `+`, `-` · 5. `<`, `<=`, `>`, `>=` · 6. `==`, `!=` · 7. `&&` · 8. `||` · 9. `? :` Ternary. Scientific notation (`1e-3`) supported. Chained tokens separated by `,`, `+`, or `-` at depth 0 combine cleanly (with angle/offset additive accumulation).

### Springs & Motion Curves (`LockExpressionEngine.qml`)
- **Spring presets (`_springPresets`):**
  - `springsmooth`: `{ k: 7.5, damping: 0.92 }` *(smooth zero-overshoot settle)*
  - `springsoft`: `{ k: 6.0, damping: 0.80 }`
  - `spring`: `{ k: 10.0, damping: 0.65 }`
  - `springsnappy`: `{ k: 14.0, damping: 0.70 }`
  - `springbouncy`: `{ k: 10.0, damping: 0.35 }`
  - Custom: `spring(tension, damping, [mass=1], [epsilon], [modulus])`
- **Signals & Morphing:**
  - `anim(condOrVar, [motion], [delayMs])` → smoothed `0.0 → 1.0` signal
  - `morph(condOrVar, fromVal, toVal, [motion], [delayMs])` → smoothed interpolation between two numbers (supports springs or curves like `OutCubic`)
  - `follow(expr, [motion])` → root wrapper making any numeric expression track smoothly with spring physics
- **Material & Qt Quick Curves:** `material` / `standard` (`0.2,0,0,1`), `decelerate` (`0,0,0.2,1`), `accelerate` (`0.4,0,1,1`), `emphasized`, `linear`, `bezier(x1,y1,x2,y2)`, `In/Out/InOut` × `Quad`, `Cubic`, `Quart`, `Quint`, `Sine`, `Expo`, `Circ`, `Back`, `Bounce`, `Elastic`.

### Complete Function Catalog (`LockFunctions.js`)
| Category | Functions |
| :--- | :--- |
| **Conditionals & Text** | `when(cond, ifTrue, [ifFalse])`, `if(...)`, `whenText(cond, ifTrue, [ifFalse])`, `join(sep, p1, p2, ...)`, `firstNonEmpty(a, b, ...)`, `plural(n, singular, pluralText)` |
| **Math & Waves** | `clamp(val, min, max)`, `lerp(a, b, t)`, `map(v, i0, i1, o0, o1)`, `remapClamp(v, i0, i1, o0, o1)`, `min(a, b)`, `max(a, b)`, `abs(x)`, `round(x)`, `floor(x)`, `ceil(x)`, `sqrt(x)`, `sign(x)`, `pow(b, e)`, `mod(a, b)`, `step(edge, x)`, `smoothstep(e0, e1, x)`, `smooth(e0, e1, x)`, `sin(rad, [amp])`, `cos(rad, [amp])`, `saw(t, [p], [min], [max])`, `triangle(t, [p], [min], [max])`, `pingpong(t, [len])`, `stagger(idx, delay, dur, t)`, `ease(curve, t)` |
| **State & Cross-Element** | `state('var')`, `prop('alias', 'property')` — readable properties (`LockElementRegistry._allowedProps`): `x`, `y`, `width`, `height`, `contentWidth`, `contentHeight`, `scale`, `scaleX`, `scaleY`, `uniformScale`, `pivotX`, `pivotY`, `rotation`, `opacity`, `elementOpacity`, `groupOffsetX`, `groupOffsetY`, `blurAmount`, `blurMax`, `glassTintOpacity`, `liquidBezel`, `liquidThickness`, `liquidIor`, `liquidDispersion`, `liquidFrost`, `liquidSaturation`, `liquidRim`, `liquidLightAngle`, `liquidTintAmount`, `isHovered`, `isPressed` |
| **Colors** | `mix(colA, colB, t)`, `alpha(col, a)`, `lighten(col, amt)`, `darken(col, amt)` (note: color strings work in `expressions.fillColor` / `textColor` / `strokeColor`, e.g. `lighten(surface, 0.1)`) |
| **Kinematics & Analog** | `spin(degPerSec)`, `add(step, intervalSec, [ease])`, `pulse(min, max, [periodSec], [ease])`, `osc(min, max, [periodSec], [ease])`, `wiggle(freq, amp)`, `random(min, max, [intervalSec])`, `timeSecond([smooth])`, `timeMinute([smooth])`, `timeHour([smooth])`, `timeHour24([smooth])`, `battery(at0, at100)`, `audiovol(at0, at1)`, `audioBand(band, [min], [max])`, `isaudioplaying(ifPlaying, ifNot)` |
| **Root Interaction** *(max 1 per property)* | `once(from, to, [ms], [delay], [ease])`, `intro(...)`, `hover(rest, onHover, [ms], [ease])`, `press(rest, onPress, [ms])`, `toggle(valA, valB, [ms], [ease])`, `cycle(v1, v2, ...)`, `steptoggle(step, [max], [ms], [ease])` |

### Hitbox & Closed Action List (`WidgetWrapper.qml` & `LockActions.qml`)
- **`hitbox` object fields:**
  - `enabled` (`bool`), `mode`: `"auto" | "rect" | "ellipse"`, `padding` (`number`), `offsetX` / `offsetY` (`number`), `width` / `height` (`number | null`), `cursor` (`"pointer" | "default"`), `consume` (`bool`), `enabledWhen` (`expression string`).
  - Dynamic hitbox dimensions/offsets can also be driven inside `obj.expressions`: `hitboxWidth`, `hitboxHeight`, `hitboxOffsetX`, `hitboxOffsetY` (all auto-scaled by `effectiveMonitorScale`).
- **`actions` events:** `onTap`, `onTapOutside`, `onHoverEnter`, `onHoverExit` (separate multiple commands with `;`, up to 16 commands per event).
- **All 11 Allowed Commands (`LockActions`):**
  1. `set(var, valExpr)` — assigns variable in nearest ancestor group with `state: {}` (else `@` root)
  2. `flip(var)` — toggles `0 ↔ 1`
  3. `inc(var, [step=1], [min=-Inf], [max=Inf], [wrap=0])`
  4. `cyclestate(var, v1, v2, ...)`
  5. `reset([var])` — resets variable (or entire scope) to preset initial value
  6. `delay(ms, actionStr)` — schedules delayed command (chainable up to depth 8, max 32 active timers)
  7. `cancel([eventName])` — cancels pending `delay(...)` timers on this element
  8. `media("play_pause" | "next" | "prev" | "shuffle" | "loop")`
  9. `fire(targetAlias, eventName)` — dispatches another object's event handler (max depth 8)
  10. `kblayout("next" | "prev" | index)` — calls `hyprctl switchxkblayout all <arg>`
  11. `notif("dismiss" | "clear_all")`

---

<a id="en-context"></a>
## 8. Context Variables, `cava` Audio, HW Sensors, `$MACROS` & `{cmd}` Allowlist

### Reactive Expression Variables (`LockExpressionEngine.qml` / `WidgetWrapper.qml`)
- **Media:** `hasMedia`, `isPlaying` (`isAudioPlaying`), `hasCover`, `mediaProgress`, `mediaPosition`, `mediaLength`, `isShuffle`, `isLoop`, `canNext`, `canPrev`, `mediaAccent`.
- **Audio Spectrum (Demand-Gated, 0% Idle CPU):** `audioPeak`, `audioBand(0..15, [min], [max])`, `audioBands`.
- **Hardware & Network (Demand-Gated):** `cpuUsage`, `ramUsage`, `cpuTemp`, `gpuTemp`, `netDownKbps`, `netUpKbps`, `isWifiConnected`, `wifiSignal`, `wifiSsid`, `isVpnActive`.
- **System & Environment:** `battery` (`batteryLevel`), `hasBattery`, `isCharging`, `volume`, `isMuted`, `isRecording`, `isMicActive`, `notifCount`, `canDismissNotif`, `isDnd`, `isNight`, `dayProgress`, `weatherTemp`.
- **Auth & Input:** `passwordLength`, `isTypingPassword`, `authState` (`"idle" | "typing" | "checking" | "fail"`), `isWrongPassword`, `isCapsLock`, `hasPendingPowerAction`, `pendingPowerAction`, `fingerprintAvailable`, `fingerprintScanning`, `fingerprintState`, `lockoutSeconds`, `pamMessage`, `keyboardLayout`, `keyboardLayoutFull`.
- **Time & Interaction:** `t`, `hour`, `minute`, `second`, `millisecond`, `liveMillisecond`, `isHovered`, `isPressed`, `baseValue`.
- **Per-Surface Multi-Monitor Variables:** `screenW`/`surfaceW`, `screenH`/`surfaceH`, `aspectRatio`, `isPortrait`, `isFocusedScreen` (`0 | 1`), `monitorScale`, `displayScale`.

### `$MACROS` (in `custom_text` & `auth_feedback`) & `{cmd}` Whitelist
- **System & HW:** `$USERNAME`, `$USER`, `$HOSTNAME`, `$HOST`, `$DISTRO`, `$KERNEL`, `$UPTIME`, `$CPU`, `$RAM`, `$CPU_TEMP`, `$GPU_TEMP`, `$NET_DOWN`, `$NET_UP`, `$WIFI_SSID`
- **Date, Weather, Media & Count:** `$DATETIME`, `$DATE`, `$DAY`, `$MONTH`, `$YEAR`, `$CITY`, `$WEATHER_TEMP`, `$TEMP_FEELS`, `$WEATHER_DESC`, `$TRACK`, `$ARTIST`, `$ALBUM`, `$LYRIC`, `$BATTERY`, `$NOTIFS`
- **Auth & Layout:** `$WRONG_PASS`, `$CAPSLOCK`, `$PAM_MSG`, `$FAILLOCK`, `$POWER_ACTION`, `$FINGERPRINT`, `$KB_LAYOUT`, `$KB_LAYOUT_FULL`
- **Commands (`{cmd}`):** Executed without `/bin/sh` only against `["date", "uptime", "cat", "uname", "whoami", "hostname", "echo", "printf", "free", "df", "sensors", "playerctl"]` (`playerctl` restricted to `status|metadata|position`; `cat` restricted to `/sys/class/power_supply/*`, `/sys/class/thermal/*`, `/proc/loadavg`, `/proc/uptime`, `/proc/meminfo`). Metacharacters (`; & | < > $ \` ( ) \ { } * ? ~`) and `/` in binary names are rejected.

---

<a id="en-recipes"></a>
## 9. Copy-Ready Patterns & Recipes

### A. Expandable Bento Media Card (`default.json` / `default_liquidglass.json`)
- Parent `group`: `positionMode: "anchor"`, `anchorX: 0, anchorY: 1`, `anchorOffsetX: 264, anchorOffsetY: -38`, `state: { "expanded": 0 }`.
- Background `shape`: `"hitbox": { "enabled": true, "mode": "rect", "cursor": "pointer", "consume": true, "enabledWhen": "hasMedia" }`, `"actions": { "onTap": "flip(expanded)", "onTapOutside": "set(expanded, 0)", "onHoverExit": "delay(5000, set(expanded, 0))", "onHoverEnter": "cancel()" }`:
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

### B. Full-Viewport Responsive Card Using `screenH / max(0.01, monitorScale)` (`default_classic.json`)
- Expandable background card height that fills HiDPI and Ultrawide screens safely without clipping:
  ```json
  "expressions": {
    "width": "morph(expanded, 600, 600, spring(10, 0.65, 1))",
    "height": "morph(expanded, 90, clamp(screenH / max(0.01, monitorScale) - 56, 460, 810), spring(10, 0.65, 1))"
  }
  ```

### C. Grouped & Centered Date + Weather Row (`group_classic_datetime` in `default_classic.json`)
Because `type: "date"` is viewport-constrained (`baseWidth` container, `textAlign: "right"`), while `weather_temp` auto-sizes tightly around `textAlign: "center"`:
1. Wrap `date`, `weather_temp`, and `weather_icon` inside a nested `group` (`groupId: "group_classic_card"`, `groupOffsetX: 0`, `groupOffsetY: 22`).
2. Align `date` with `textAlign: "right"` (`baseWidth: 300`, `groupOffsetX: -69` → right edge `+81`), `weather_temp` with `textAlign: "center"` at `groupOffsetX: 104`, and `weather_icon` at `groupOffsetX: 136`, all sharing relative `groupOffsetY: "morph(isFocusedScreen, 48, 0, spring(10, 0.65, 1))"`.

### D. Left-Anchored Progress Bar Fill
```json
"expressions": {
  "width": "304 * mediaProgress",
  "groupOffsetX": "-152 + (304 * mediaProgress) / 2"
}
```

### E. Analog Clock Hands (`pivotY: 1.0`)
1. Center hands on dial (`groupOffsetX: 0, groupOffsetY: 0`), set `pivotX: 0.5, pivotY: 1.0`.
2. Assign `rotation`: Hour `timeHour(true)`, Minute `timeMinute(true)`, Second smooth `timeSecond(true)` (or 1 Hz `timeSecond(false)`).

---

<a id="en-editor"></a>
## 10. Visual Editor Overview & Keyboard Shortcuts

Launch on Wayland with `QS_LOCK_EDIT=1` to inspect, drag/align with smart guides, simulate any resolution + HiDPI scale (`BottomHintBar`), preview states (`F8`), undo/redo differentially, and clone/export presets.

| Category | Shortcut | Action |
| :--- | :--- | :--- |
| **Panels & View** | `F1` / `Ctrl+H` | Toggle bottom bar |
| | `F2` / `H` | Hide HUD and preview interactive lockscreen |
| | `F3` / `L` | Toggle **Layers** panel |
| | `F4` / `P` | Toggle **Inspector** panel |
| | `F5` / `G` | Toggle composition guidelines |
| | `F6` / `R` | Reset canvas Zoom & Pan |
| | `F7` / `X` | Toggle live wallpaper Parallax preview |
| | `F8` / `T` | Toggle Password / State Simulator |
| **Editing** | `Ctrl+S` | Save current preset |
| | `Ctrl+Z` / `Ctrl+Y` | Undo / Redo |
| | `Ctrl+C` / `Ctrl+V` / `Ctrl+D` | Copy / Paste / Duplicate |
| | `Ctrl+G` | Group / Ungroup selection |
| | `Del` / `Arrows (+Shift)` / `[` `]` | Delete / Nudge 1px (10px) / Z-order |
| **Canvas** | `Ctrl+Wheel` / `Space+Drag` / `Shift+Drag` / `Esc` | Zoom / Pan / Axis lock / Deselect |

---

<a id="guía-en-español"></a>
# Guía en Español — Referencia Completa y Skill para Crear Presets V2

## Índice de Contenidos (ES)
1. [Archivos de Presets, Hot-Reload y Reglas de Nombres](#es-archivos)
2. [Cómo Funciona el Escalado Automático y HiDPI (Sin Escribir Expresiones)](#es-escalado)
3. [Skill para Crear Presets desde 0 (`schemaVersion: 2`) — Personas e IAs](#es-skill)
4. [Catálogo Completo de los 34 Widgets y Propiedades por Tipo](#es-widgets)
5. [Liquid Glass, Desenfoque Compartido y Recorte de Profundidad (`wallpaper_mask`)](#es-efectos)
6. [Notificaciones Dinámicas y Grupos Plantilla](#es-notificaciones)
7. [Motor de Expresiones V2, Resortes Físicos, Funciones, Hitbox y Acciones](#es-expresiones)
8. [Variables de Contexto, Espectro `cava`, Sensores HW, `$MACROS` y Comandos `{cmd}`](#es-contexto)
9. [Recetas y Patrones Copiables](#es-recetas)
10. [Editor Visual y Atajos de Teclado](#es-editor)

---

<a id="es-archivos"></a>
## 1. Archivos de Presets, Hot-Reload y Reglas de Nombres

### Rutas y Resolución
- **Presets predeterminados (integrados en el repo, solo lectura):**
  `CripertoShell/modules/lockscreen/presets/`
  - `default.json` — Moderno (Por defecto)
  - `default_liquidglass.json` — Liquid Glass
  - `default_classic.json` — Clásico
- **Presets del usuario y estado activo en runtime:**
  `$XDG_CONFIG_HOME/cripertoshell/presets/lockscreens/` (por defecto `~/.config/cripertoshell/presets/lockscreens/`)
  - `<nombre>.json` — Presets creados, clonados o editados
  - `active.json` — Symlink al preset activo que lee `LockscreenState.qml`
  - `~/.config/cripertoshell/lockscreen.conf` — Nombre de `activePreset` y ajustes del lockscreen
  - `$XDG_CACHE_HOME/cripertoshell/lockscreen_autosave.json` — Autoguardado cada 30s ante cierres inesperados

### Reglas de Nombres (`PresetSanitizer.js`)
- Expresión válida: `/^[A-Za-z0-9_\-áéíóúÁÉÍÓÚñÑüÜ]{1,64}$/`
- Prohibido: espacios, `/`, `\`, `..`, empezar por `.` o `-`, o > 64 caracteres.
- Nombres reservados (no se sobrescriben): `default`, `default_liquidglass`, `default_classic`, `active`. Si modificas un preset predeterminado en el editor y guardas sin renombrar, `PresetManager.qml` lo clona automáticamente con tus cambios.

### Hot-Reload vs `qs-reload`
- **Modificar un `.json` de preset:** `LockscreenState.qml` usa `FileView { watchChanges: true }` sobre `active.json` y el archivo del preset; **se recarga en vivo (hot-reload) sin ejecutar `qs-reload`**.
- **Modificar código `.qml` / `.js`:** Requiere ejecutar `qs-reload` y validar con `quickshell-qmllint --root CripertoShell <archivo.qml>`.

---

<a id="es-escalado"></a>
## 2. Cómo Funciona el Escalado Automático y HiDPI (Sin Escribir Expresiones)

**Respuesta directa:** Que los widgets se agranden o achiquen proporcionalmente según la resolución y escala del monitor **lo resuelve el motor en código automáticamente** ([LockGeometry.js](file:///home/tomas/.config/quickshell/CripertoShell/modules/lockscreen/LockGeometry.js#L74-L178) y [WidgetWrapper.qml](file:///home/tomas/.config/quickshell/CripertoShell/modules/lockscreen/widgets/WidgetWrapper.qml#L159)), **no hace falta escribir ninguna expresión manual** en cada elemento. Al crear un preset simplemente diseñas sobre coordenadas fijas de referencia `1920 × 1080` (`schemaVersion: 2`, `refWidth: 1920`, `refHeight: 1080`) con `responsiveScale: true` y `scaleMode: "fitMin"`.

### Cómo Calcula el Código `effectiveMonitorScale` (`LockGeometry.js`)
1. **El detalle clave de Wayland HiDPI (`screen.width` vs `displayScale`):**
   En Wayland / Hyprland, Qt entrega `screen.width` (`screenW`) y `screen.height` (`screenH`) en **píxeles lógicos del compositor** (`píxelesFísicos / displayScale`). Por ejemplo, en un monitor `2560×1080` con escala `1.60×` en Hyprland, el viewport lógico mide `1600×675`. Si el código dividiera directo `1600 / 1920`, anularía la escala `1.60×` del sistema y todo se vería igual que a `1.00×`.
2. **Cómo lo resuelve `LockGeometry.js`:**
   - `resolveScreenDisplayScale(sc, hMon)` lee la escala real (incluso fraccional: `1.25`, `1.50`, `1.60`) desde `HyprlandMonitor.scale` (con respaldo a `ShellScreen.devicePixelRatio`, acotado a `[0.5, 3.0]`). En el simulador del editor (`BottomHintBar`), usa `previewScale`.
   - `getScreenScaleFactors(sw, sh, refW, refH, dpr)` reconstruye píxeles físicos (`physW = sw * dpr`, `physH = sh * dpr`):
     ```text
     sx = physW / refW
     sy = physH / refH
     rawFit = min(sx, sy)
     ```
   - **Tope seguro anti-recorte cuando `dpr > 1.001`:**
     Para que subir la escala HiDPI agrande los widgets sin expulsar tarjetas centrales ni recortar bordes en el viewport lógico:
     ```text
     safeW = sw / (0.60 * refW)
     safeH = sh / (0.52 * refH)
     safeFit = min(safeW, safeH)
     fitMin = min(rawFit, safeFit)
     ```
   - Ejemplo real: en `2560×1080` a `1.60×` (`1600×675` lógicos), `rawFit = 1.0` y `safeFit = 1.2019` → `fitMin = 1.0` lógico, que el compositor estira a `1.60×` en pantalla (`+60%` de tamaño visual real respecto a `1.00×`). En `3440×1440` a `1.60×` (`2150×900` lógicos), `fitMin = 1.3333` (`1440 / 1080`), creciendo también `+60%`.
3. **Qué escala automáticamente el motor con `effectiveMonitorScale`:**
   - Tamaños (`baseWidth`, `baseHeight`, `hitbox.width`/`height`/`padding`)
   - Tipografías (`baseFontSize`, `letterSpacing`)
   - Desfases (`groupOffsetX`, `groupOffsetY`, `anchorOffsetX`, `anchorOffsetY`, `hitbox.offsetX`/`offsetY`)
   - Contornos (`strokeWidth`), radios de esquina (`radiusUniform`, `radiusTopLeft..BottomLeft`), sombras (`shadowOffsetX`/`Y`) y Liquid Glass (`liquidBezel`, `liquidThickness`).
4. **Herencia en Grupos:**
   Todo hijo dentro de un grupo (incluso grupos anidados hasta 64 niveles) hereda automáticamente `responsiveScale` y `scaleMode` de su **grupo raíz**.

### Criterios de `scaleMode` y Posicionamiento (`positionMode`)
- **`scaleMode`:** `"fitMin"` *(por defecto, proporcional equilibrado)* · `"height"` · `"width"` · `"none"` (`1.0` fijo).
- **`positionMode` (nivel raíz / grupos raíz):**
  - `"ratio"`: `posX = posX_ratio * screenWidth`, `posY = posY_ratio * screenHeight`.
  - `"anchor"`: fija a la cuadrícula 3×3 (`anchorX`, `anchorY` en `{0.0, 0.5, 1.0}`) + píxeles escalados: `anchorX * screenWidth + anchorOffsetX * effectiveMonitorScale`. Ideal para esquinas/bordes en Ultrawide o Vertical.

### Regla de Oro de Unidades al Escribir Expresiones
- Como `WidgetWrapper` multiplica `width`, `height`, `baseFontSize`, `groupOffsetX`, `groupOffsetY`, `hitboxWidth`, `hitboxHeight`, `hitboxOffsetX`, `hitboxOffsetY` y `radiusUniform` por `effectiveMonitorScale`, **escribe las fórmulas en píxeles de diseño sin escalar (`1920×1080 @ 1.0×`)**.
- **Única excepción:** `screenW`/`surfaceW`, `screenH`/`surfaceH` y `prop(alias, 'width' | 'height' | 'contentWidth' | 'contentHeight')` **ya están en píxeles lógicos escalados**. Cuando compares o limites contra ellos dentro de una expresión de tamaño/offset, divide por `max(0.01, monitorScale)`:
  ```text
  clamp(screenH / max(0.01, monitorScale) - 56, 460, 810)
  ```

---

<a id="es-skill"></a>
## 3. Skill para Crear Presets desde 0 (`schemaVersion: 2`) — Personas e IAs

Sigue estos pasos deterministas para generar un preset JSON válido de cero sin tocar código QML.

### Paso 1: Estructura Raíz Obligatoria
```json
{
  "schemaVersion": 2,
  "refWidth": 1920,
  "refHeight": 1080,
  "name": "mi_preset_v2",
  "state": {
    "expanded": 0
  },
  "meta": {},
  "objects": []
}
```
- `state` (opcional): variables globales reactivas (`scopeId = "@"`).
- `objects`: lista ordenada de elementos visuales, grupos y máscaras (`zIndex` define el orden de apilado).

### Paso 2: Campos Comunes de Objeto y Rangos Seguros (`PresetSanitizer.js`)
Cada objeto requiere `id` único no vacío y `type` válido:
- **Jerarquía y Pantalla:** `name`, `alias` (para `prop()` y `fire()`), `zIndex`, `visible` (`true`), `locked` (`false`), `groupId` (`null`/`""`/ID padre), `childrenIds` (`[]` o hijos ordenados en grupos), `collapsed` (`false`), `targetScreen` (`"all" | "primary" | "secondary" | "portrait" | "landscape" | "<output>"`), `targetScreenDesc`, `focusMode` (`"always" | "focused_only" | "ambient_only"`), `responsiveScale` (`true`), `scaleMode` (`"fitMin"`).
- **Posición y Geometría:** `positionMode` (`"ratio" | "anchor"`), `anchorX`/`anchorY` (`0..1`), `anchorOffsetX`/`anchorOffsetY`, `posX_ratio`/`posY_ratio` (`-2..3`), `groupOffsetX`/`groupOffsetY`, `baseWidth`/`baseHeight` (`2..8000`), `scaleX`/`scaleY`/`uniformScale` (`0.01..25`), `rotation` (`-3600..3600`), `pivotX`/`pivotY` (`0.5`), `perspectiveX`/`perspectiveY`, `perspectiveDistance` (`800`), `elementOpacity` (`0..1`), `parallaxFollow` (`false`), `parallaxFactor` (`1`).
- **Color, Borde, Sombra, Blur y Vidrio:**
  - Color relleno/texto: `textColorChoice`, `isCustomColor`, `customHex`, `customHue`, `customSat`, `customVal`, `fillAlpha` (`0..1`), `gradient`.
  - Tokens semánticos (`ColorUtils.qml`): `accent`, `mediaAccent`, `text`, `muted`, `subtext`, `background`, `surface`, `border`, `warning`, `danger`, `success`, `white`, `black`, `color0`..`color15`.
  - Borde: `strokeEnabled`, `strokeWidth` (`0..100`), `strokeColorChoice`, `isCustomStrokeColor`, `customStrokeHex`/`Hue`/`Sat`/`Val`, `strokeGradient`.
  - Sombra: `shadowEnabled`, `shadowOffsetX`/`Y`, `shadowBlur`, `shadowColorChoice`, `isCustomShadowColor`, `customShadowHex`/`Hue`/`Sat`/`Val`, `customShadowAlpha` (`0..1`).
  - Blur/Glass: `blurEnabled`, `blurAmount` (`0..1`), `blurMax` (`0..128`), `glassTintOpacity`, `liquidGlassEnabled`, `liquidBezel`, `liquidThickness`, `liquidIor`, `liquidDispersion`, `liquidFrost`, `liquidSaturation`, `liquidRim`, `liquidLightAngle`, `liquidTintAmount`.
- **Degradado (`gradient` / `strokeGradient`):** `enabled`, `type` (`"linear" | "radial" | "angular" | "diamond"`), `p0x,p0y,p1x,p1y,p2x,p2y`, `stops: [{ pos, colorChoice, isCustom, hex, alpha }]`.
- **Formas (`shapeType`):** `"rectangle"` (`radiusUniform` o `radiusIndependent: true` + `radiusTopLeft..BottomLeft`), `"circle"` (`circleRatio` `0..0.95` dona, `circleStart`, `circleSweep`), `"triangle"`/`"polygon"` (`polygonSides`, `polygonRadius`), `"star"` (`starPoints`, `starRatio`, `starRadius`).
- **Dinámica:** `visibleCondition`, `fadeInMs` (`150`), `fadeOutMs` (`150`), `fadeDelayMs` (`0`), `expressions` (`{}`), `hitbox` (`{}`), `actions` (`{}`), `state` (`{}` en grupos).

### Paso 3: Reglas Críticas para Grupos (y Grupos Anidados)
1. **Sincronía bidireccional:** Si el hijo tiene `"groupId": "grp_1"`, `"grp_1"` **debe** contener el `id` del hijo en `"childrenIds"`. Sin ciclos.
2. **Dimensiones en grupos:** Define siempre `baseWidth`, `baseHeight`, `groupWidth` y `groupHeight`.
3. **Animaciones sobre hojas, no sobre `"type": "group"`:** `LockGeometry.getGroupWorldPos` lee las coordenadas estáticas del grupo; los `LockPropertyDriver` de `expressions` corren en los widgets hijos renderizados (y heredan el `state` del grupo). Pon los `expressions` animados en los **hijos** del grupo.

### Paso 4: Checklist de Validación del Preset
1. Validar sintaxis JSON (`python3 -B -m json.tool`), IDs únicos, tipos existentes en `KNOWN_TYPES`, y que ningún widget estático referencie `second` sin motivo (evita despertares cada segundo).
2. Probar en el **Simulador de Viewport (`BottomHintBar`)** en `1080p`, `1680×1050`, `2560×1080 @ 1.0×` y `1.6×`, `3440×1440 @ 1.0×` y `1.6×`, y Vertical `1080×1920`.
3. Validar con el **Simulador de Estado (`F8`)**: contraseñas largas, error de clave, CapsLock, reproductor con/sin portada y foco entre pantallas.

---

<a id="es-widgets"></a>
## 4. Catálogo Completo de los 34 Widgets y Propiedades por Tipo

- **Estructura y Recorte:** `group` (`320×130`), `shape` (`240×160`), `wallpaper_mask` (`360×200`, `isMask: true`, `maskTargetIds`, `maskModelName`, `invertMask`, `maskChoke`, `maskFeather`).
- **Hora, Fecha y Texto:**
  - `clock` (`320×130`): `timeFormat`: `0` (`hh:mm`), `1` (`hh:mm:ss`), `2` (`hh:mm AP`), `3` (`hh`), `4` (`mm`), `5` (`ss`), `6` (`hh\nmm`), `7..10` (dígitos separados de hora/minuto). Se autoajusta exactamente al ancho del texto.
  - `date` (`280×40`): `dateFormat`: `0` (Larga localizada), `1` (`DD/MM/YYYY`), `2` (`Mes D, YYYY`). Usa ancho fijo de viewport (`baseWidth` con marquee si desborda); usa `textAlign` para alinear.
  - `custom_text` (`280×50`): `customContent` con texto plano, `$MACROS`, `{{ expr }}` y `{cmd}`.
  - **Tipografía:** `fontChoice`: `0` (Display), `1` (UI), `2` (Redondeada), `3` (`monospace`), o `useSystemFont: true` + `customFontFamily`; `fontWeight`, `fontItalic`, `baseFontSize`, `letterSpacing`, `textAlign`, `depthCutoutMode` (`"normal" | "limit_50"`), `depthCutoutThreshold` (`50`).
- **Autenticación:**
  - `password_input` (`280×44`): `shakeOnFail`, `useCustomShapes`, `glyphGroupId`, `glyphDistribution` (`"cycle" | "random"`), `glyphSize`, `glyphSpacing`. Combínalo con un `shape` detrás para crear cápsulas o bordes a medida.
  - `password_submit` (`44×44`): `iconName`, `autoFingerprintIcon` (cambia automáticamente a `fingerprint.svg`/`fingerprint-off.svg`), `hoverPressEffects`.
  - `auth_feedback` (`320×40`): vacío = prioridad automática (`$WRONG_PASS`, `$FAILLOCK`, `$PAM_MSG`, `$POWER_ACTION`, `$CAPSLOCK`); acepta plantilla propia, `previewState` (`"fail" | "caps" | "action" | "pam" | "fingerprint"`), colores y textos override.
- **Energía:** `power_shutdown`, `power_reboot`, `power_suspend`, `power_logout`, `power_button` (`44×44`; `powerAction`, `iconName`, `hoverPressEffects`).
- **Multimedia Modular (MPRIS):** `media` (`380×130` legacy), `media_art` (`160×160`; `hideWhenNoCover`, `hideWhenNoMedia`, `coverPlaceholderColor`, `isCustomCoverColor`), `media_title` (`260×32`), `media_artist` (`220×26`), `media_position` / `media_duration` (`60×24`), `media_lyrics` (`320×42`), `media_prev` / `media_play_pause` / `media_next` / `media_shuffle` / `media_loop` / `media_button` (`44×44`; `iconName`, `mediaAction`, `hoverPressEffects`).
- **Sensores, Estado y Notificaciones:** `weather_temp` (`80×40`), `weather_icon` (`36×36`), `battery` (`190×64`), `progress_widget` (`220×22`; `progressStyle`: `"bar" | "ring"`, `progressSource`: `"mediaProgress" | "battery" | "cpuUsage" | "ramUsage" | "dayProgress" | "volume" | "custom"`, `progressThickness`, `progressShowLabel`), `user_avatar` (`88×88`), `status_pill` (`136×32`; `statusKind`: `"wifi" | "bluetooth" | "battery" | "recording" | "mic" | "dnd" | "kbd"`), `notif_badge` (`72×34`; `hideWhenEmpty`), `notif_list` (`360×340`; `templateGroupId`, `flowDirection`, `cardSpacing`, `maxItems`, `stackEffect`: `"list" | "cascade"`, `dismissMode`: `"swipe" | "button" | "both" | "none"`, `swipeThreshold`, `privacyOverride`: `"inherit" | "full" | "hide_body" | "count_only"`), `notif_icon` (`42×42`; `notifImageRole`: `"appIcon" | "image"`).

---

<a id="es-efectos"></a>
## 5. Liquid Glass, Desenfoque Compartido y Recorte de Profundidad (`wallpaper_mask`)

- **Arquitectura de FBO Único por Pantalla:** Los widgets con `liquidGlassEnabled` o `blurEnabled` comparten una única fuente de textura (`sharedWallpaperGlassSource` / `sharedBlurredWallpaperSource`) por monitor y se desactivan automáticamente con **Gamemode**.
- **Liquid Glass:** `liquidBezel`, `liquidThickness`, `liquidIor`, `liquidDispersion`, `liquidFrost`, `liquidSaturation`, `liquidRim`, `liquidLightAngle`, `liquidTintAmount`.
- **Recorte de Profundidad (`wallpaper_mask`):** Selecciona objetivos en `maskTargetIds`. Con `depthCutoutMode: "limit_50"`, **Smart Character Pass** evalúa el % de oclusión (`depthCutoutThreshold`, 50% por defecto) por carácter individual para pasar detrás del sujeto solo las cifras cubiertas.

---

<a id="es-notificaciones"></a>
## 6. Notificaciones Dinámicas y Grupos Plantilla

- **Puente IPC Unificado (`LockEnv`):** Sincroniza notificaciones leídas y no leídas desde `NotificationStore` sin disputar `org.freedesktop.Notifications`.
- **Grupos Plantilla (`isNotifTemplateGroup: true`):** Arma un grupo (usualmente fuera de pantalla en `posY_ratio: -0.15`), enlázalo en `notif_list.templateGroupId` y usa en `custom_text` las variables `{notif.app}`, `{notif.appName}`, `{notif.title}`, `{notif.content}`, `{notif.body}`, `{notif.time}`, `{notif.index}`, `{notif.urgency}`, junto con `notif_icon` (`appIcon` / `image`) y botones con `actions.onTap: "notif('dismiss')"` o `"notif('clear_all')"`.

---

<a id="es-expresiones"></a>
## 7. Motor de Expresiones V2, Resortes Físicos, Funciones, Hitbox y Acciones

### Precedencia y Curvas
1. `()` · 2. `! + -` unarios · 3. `* / %` · 4. `+ -` · 5. `< <= > >=` · 6. `== !=` · 7. `&&` · 8. `||` · 9. `? :`.
- **Resortes (`_springPresets`):** `springsmooth` (`k: 7.5, d: 0.92`), `springsoft` (`6.0, 0.80`), `spring` (`10.0, 0.65`), `springsnappy` (`14.0, 0.70`), `springbouncy` (`10.0, 0.35`), o `spring(k, damping, [mass], [eps], [modulus])`.
- **Curvas y señales:** `anim(cond, [motion], [delayMs])`, `morph(cond, desde, hasta, [motion], [delayMs])`, `follow(expr, [motion])`, `material`/`standard`, `decelerate`, `accelerate`, `emphasized`, `linear`, `bezier(x1,y1,x2,y2)`, y curvas `In/Out/InOut` de Qt (`Quad`, `Cubic`, `Quart`, `Quint`, `Sine`, `Expo`, `Circ`, `Back`, `Bounce`, `Elastic`).

### Catálogo de Funciones (`LockFunctions.js`)
- **Condicionales y Texto:** `when`, `if`, `whenText`, `join`, `firstNonEmpty`, `plural`.
- **Matemáticas y Ondas:** `clamp`, `lerp`, `map`, `remapClamp`, `min`, `max`, `abs`, `round`, `floor`, `ceil`, `sqrt`, `sign`, `pow`, `mod`, `step`, `smoothstep`, `smooth`, `sin`, `cos`, `saw`, `triangle`, `pingpong`, `stagger`, `ease`.
- **Estado y Propiedades:** `state('var')`, `prop('alias', 'propiedad')` (`x`, `y`, `width`, `height`, `contentWidth`, `contentHeight`, `scale`, `scaleX`, `scaleY`, `uniformScale`, `pivotX`, `pivotY`, `rotation`, `opacity`, `elementOpacity`, `groupOffsetX`, `groupOffsetY`, `blurAmount`, `blurMax`, `glassTintOpacity`, `liquidBezel..liquidTintAmount`, `isHovered`, `isPressed`).
- **Color:** `mix`, `alpha`, `lighten`, `darken`.
- **Cinemática y Reloj:** `spin`, `add`, `pulse`, `osc`, `wiggle`, `random`, `timeSecond`, `timeMinute`, `timeHour`, `timeHour24`, `battery`, `audiovol`, `audioBand`, `isaudioplaying`.
- **Tokens Raíz (máx. 1 por propiedad):** `once`, `intro`, `hover`, `press`, `toggle`, `cycle`, `steptoggle`, `follow`.

### Hitbox y Acciones (`WidgetWrapper.qml` & `LockActions.qml`)
- **`hitbox`:** `enabled`, `mode` (`"auto" | "rect" | "ellipse"`), `padding`, `offsetX`, `offsetY`, `width`, `height`, `cursor` (`"pointer" | "default"`), `consume`, `enabledWhen`. Soporta también `expressions.hitboxWidth`, `hitboxHeight`, `hitboxOffsetX`, `hitboxOffsetY`.
- **`actions`:** eventos `onTap`, `onTapOutside`, `onHoverEnter`, `onHoverExit` (hasta 16 comandos separados por `;`).
- **Las 11 acciones permitidas:** `set`, `flip`, `inc`, `cyclestate`, `reset`, `delay`, `cancel`, `media`, `fire`, `kblayout`, `notif`.

---

<a id="es-contexto"></a>
## 8. Variables de Contexto, Espectro `cava`, Sensores HW, `$MACROS` y Comandos `{cmd}`

- **Multimedia:** `hasMedia`, `isPlaying` (`isAudioPlaying`), `hasCover`, `mediaProgress`, `mediaPosition`, `mediaLength`, `isShuffle`, `isLoop`, `canNext`, `canPrev`, `mediaAccent`.
- **Audio (bajo demanda):** `audioPeak`, `audioBand(0..15, [min], [max])`, `audioBands`.
- **Hardware y Red (bajo demanda):** `cpuUsage`, `ramUsage`, `cpuTemp`, `gpuTemp`, `netDownKbps`, `netUpKbps`, `isWifiConnected`, `wifiSignal`, `wifiSsid`, `isVpnActive`.
- **Sistema y Autenticación:** `battery` (`batteryLevel`), `hasBattery`, `isCharging`, `volume`, `isMuted`, `isRecording`, `isMicActive`, `notifCount`, `canDismissNotif`, `isDnd`, `isNight`, `dayProgress`, `weatherTemp`, `passwordLength`, `isTypingPassword`, `authState`, `isWrongPassword`, `isCapsLock`, `hasPendingPowerAction`, `pendingPowerAction`, `fingerprintAvailable`, `fingerprintScanning`, `fingerprintState`, `lockoutSeconds`, `pamMessage`, `keyboardLayout`, `keyboardLayoutFull`.
- **Tiempo y Superficie:** `t`, `hour`, `minute`, `second`, `millisecond`, `liveMillisecond`, `isHovered`, `isPressed`, `baseValue`, `screenW`/`surfaceW`, `screenH`/`surfaceH`, `aspectRatio`, `isPortrait`, `isFocusedScreen` (`0 | 1`), `monitorScale`, `displayScale`.
- **Macros (`$MACRO`):** `$USERNAME`, `$USER`, `$HOSTNAME`, `$HOST`, `$DISTRO`, `$KERNEL`, `$UPTIME`, `$CPU`, `$RAM`, `$CPU_TEMP`, `$GPU_TEMP`, `$NET_DOWN`, `$NET_UP`, `$WIFI_SSID`, `$DATETIME`, `$DATE`, `$DAY`, `$MONTH`, `$YEAR`, `$CITY`, `$WEATHER_TEMP`, `$TEMP_FEELS`, `$WEATHER_DESC`, `$TRACK`, `$ARTIST`, `$ALBUM`, `$LYRIC`, `$BATTERY`, `$NOTIFS`, `$WRONG_PASS`, `$CAPSLOCK`, `$PAM_MSG`, `$FAILLOCK`, `$POWER_ACTION`, `$FINGERPRINT`, `$KB_LAYOUT`, `$KB_LAYOUT_FULL`.
- **Comandos `{cmd}`:** Lista blanca estricta sin `/bin/sh`: `date`, `uptime`, `cat` (solo `/sys/class/power_supply/`, `/sys/class/thermal/`, `/proc/loadavg`, `/proc/uptime`, `/proc/meminfo`), `uname`, `whoami`, `hostname`, `echo`, `printf`, `free`, `df`, `sensors`, `playerctl status|metadata|position`. Bloquea `; & | < > $ \` ( ) \ { } * ? ~`.

---

<a id="es-recetas"></a>
## 9. Recetas y Patrones Copiables

- **Tarjeta Bento Expandible (`state: { "expanded": 0 }`):**
  `hitbox: { enabled: true, mode: "rect", cursor: "pointer", consume: true, enabledWhen: "hasMedia" }`, `actions: { onTap: "flip(expanded)", onTapOutside: "set(expanded, 0)", onHoverExit: "delay(5000, set(expanded, 0))", onHoverEnter: "cancel()" }`, y `height: "morph(expanded, 54, 192, springsmooth)"`.
- **Tarjeta Adaptativa a Altura Lógica (como `default_classic.json`):**
  ```json
  "height": "morph(expanded, 90, clamp(screenH / max(0.01, monitorScale) - 56, 460, 810), spring(10, 0.65, 1))"
  ```
- **Fila Agrupada y Centrada de Fecha + Clima (`group_classic_datetime`):**
  Agrupa `date`, `weather_temp` y `weather_icon` en un grupo hijo centrado `(0, 22)` con `date` en `textAlign: "right"` (`baseWidth: 300`, `groupOffsetX: -69`), `weather_temp` en `textAlign: "center"` (`104`) y `weather_icon` en `136`, usando `groupOffsetY` relativo (`"morph(isFocusedScreen, 48, 0, spring(10, 0.65, 1))"`).
- **Barra de Progreso Anclada a la Izquierda:** `"width": "304 * mediaProgress"`, `"groupOffsetX": "-152 + (304 * mediaProgress) / 2"`.
- **Reloj Analógico con Pivote en Base (`pivotY: 1.0`):** Agujas centradas en `(0, 0)` con rotación `timeHour(true)`, `timeMinute(true)`, `timeSecond(true)` (o `false` para 1 Hz).

---

<a id="es-editor"></a>
## 10. Editor Visual y Atajos de Teclado

Lanza en Wayland con `QS_LOCK_EDIT=1` para editar visualmente con guías inteligentes, simular resoluciones y escalas HiDPI (`BottomHintBar`), probar estados (`F8`), historial Deshacer/Rehacer y exportar JSON.

| Categoría | Atajo | Acción |
| :--- | :--- | :--- |
| **Paneles y Vista** | `F1` / `Ctrl+H` · `F2` / `H` | Barra inferior · Ocultar HUD y probar |
| | `F3` / `L` · `F4` / `P` | Panel **Capas** · Panel **Inspector** |
| | `F5` / `G` · `F6` / `R` · `F7` / `X` · `F8` / `T` | Guías · Reiniciar zoom · Parallax · Simulador de Estado |
| **Edición** | `Ctrl+S` · `Ctrl+Z` / `Ctrl+Y` | Guardar · Deshacer / Rehacer |
| | `Ctrl+C` / `Ctrl+V` / `Ctrl+D` / `Ctrl+G` | Copiar / Pegar / Duplicar / Agrupar |
| | `Del` · `Flechas (+Shift)` · `[` `]` | Eliminar · Mover 1px (10px) · Orden Z |
| **Lienzo** | `Ctrl+Rueda` · `Espacio+Arrastrar` · `Shift+Arrastrar` · `Esc` | Zoom · Paneo · Bloquear eje · Deseleccionar |
