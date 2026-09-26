# Cómo hacer un `.qml` compatible con i18n

Guía corta para que cualquier `.qml` nuevo (o existente) use el sistema de
traducciones de Quickshell. El archivo de referencia que aplica TODO lo de
abajo es `Designs/kitchen-sink.qml`.

> **TL;DR**
> 1. Asegurate de que `I18n` esté disponible en tu proceso (symlink + `import "."`).
> 2. Reemplazá cada string visible por `I18n.t("categoría.grupo.clave")`.
> 3. Agregá la clave a `languages/es_es/<categoría>.json`, `languages/es_ar/<categoría>.json` y `languages/en/<categoría>.json`.
> 4. Para data en modelos (Repeater, ListModel), usá `labelKey` (clave string)
>    y resolvé con `I18n.t(modelData.labelKey)` en el delegate.

---

## 1. Hacer disponible el singleton `I18n`

Hay dos casos según cómo se ejecute tu `.qml`:

### a) Archivo dentro del shell principal (`shell.qml` y árbol)

Ya está disponible automáticamente — el `qmldir` raíz registra
`singleton I18n 1.0 Singletons/I18n.qml`. Solo necesitás:

```qml
import "."   // si no estaba ya
```

(Muchos .qml ya tienen `import "."` para acceder a `Theme`, así que probablemente
no haya que tocar nada.)

### b) Archivo standalone ejecutado con `qs -p` (proceso aislado)

Cada `qs -p <ruta>` instancia su propio QML engine; los singletons del shell
principal NO se comparten. Hay que dar acceso local al singleton:

```sh
# Desde la raíz del proyecto:
ln -sf ../Singletons/I18n.qml <tu_carpeta>/I18n.qml
```

Si tu carpeta no tiene `qmldir`, alcanza con eso (auto-discovery vía
`import "."` desde el `.qml` standalone — mismo patrón que `Theme.qml`).

Si tu carpeta **sí tiene** `qmldir` (`modules/lockscreen/`, `modules/game_overlay/`),
agregale la línea:

```
singleton I18n 1.0 I18n.qml
```

**Ejemplo aplicado** — `Designs/`:
```
Designs/
├── I18n.qml -> ../Singletons/I18n.qml   ← symlink
├── Theme.qml -> ../Theme.qml
└── kitchen-sink.qml                      ← usa I18n.t() libremente
```

---

## 2. Reemplazar strings visibles

### Caso simple: literal en `text:` / `label:` / `placeholderText:`

Antes:
```qml
Text { text: "Cancelar" }
```

Después:
```qml
Text { text: I18n.t("common.actions.cancel") }
```

### Cascada de fallback

`I18n.t("foo.bar")` busca en este orden:

1. `languages/<idioma_activo>/<categoría>.json` (ej. `es/common.json`)
2. `languages/en/<categoría>.json` (fallback obligatorio)
3. Argumento `fallback` opcional → `I18n.t("foo.bar", "Default")`
4. La clave cruda como último recurso (`"foo.bar"`) — útil para detectar
   huecos visualmente.

### Reusar antes de duplicar

Antes de inventar una clave nueva, buscá en `languages/en/common.json`:

| Si tu string es… | Usá clave |
|------------------|-----------|
| Aplicar / Cancelar / Guardar / Cerrar | `common.actions.apply` / `.cancel` / `.save` / `.close` |
| Buscar… / Cargando… / Reintentar | `common.actions.search` / `.loading` / `.retry` |
| Contraseña / Contraseña… / Contraseña incorrecta | `common.auth.password` / `.password_placeholder` / `.password_wrong` |
| Sin título / Estándar / Ahorro de energía | `common.states.untitled` / `.standard` / `.powersave` |
| Activo / Inactivo / Conectado / Desconectado | `common.states.active` / `.inactive` / `.connected` / `.disconnected` |
| Habilitado / Deshabilitado | `common.states.enabled` / `.disabled` |
| Días / Meses (arrays) | `common.calendar.days_long`, `.months_title` (usar `I18n.tArr()`) |

Solo agregá fuera de `common` si el string es realmente específico de tu área.

### Convención de claves

`categoría.grupo.nombre_snake_case`. Ejemplos:

- `common.actions.apply`
- `applets.battery.powersave`
- `config.system.language.title`
- `designs.icons.terminal`

---

## 3. Agregar la clave al JSON

Por **cada string nuevo** que metas, agregalo al menos en:

- `languages/es_es/<categoría>.json` y `languages/es_ar/<categoría>.json` (español España y Argentina)
- `languages/en/<categoría>.json` (fallback obligatorio)

El resto de idiomas (`pt`, `de`, …) son opcionales — si faltan, el cascada
muestra el `en`.

Estructura anidada según las partes de la clave:

```json
// languages/es_ar/common.json
{
  "actions": { "apply": "Aplicar", "cancel": "Cancelar" },
  "states":  { "active": "Activo", "untitled": "Sin título" }
}
```

> **¿Necesitás una categoría NUEVA** (un `.json` que no existe)?
> 1. Crear `languages/{es,en,...}/<nueva>.json` con `{}` inicial.
> 2. Editar `Singletons/I18n.qml`:
>    - Agregar `property var _a<Nueva>: ({})` y `property var _f<Nueva>: ({})`.
>    - Sumar `nueva: _aNueva` y `nueva: _fNueva` a los objetos `strings`
>      y `stringsFallback`.
>    - Agregar 2 `FileView`s al final (uno activo, uno fallback) imitando
>      a `designs`.
> 3. Sumar la entrada al cuadro de `languages/TRANSLATORS_GUIDE.md`.

---

## 4. Strings dentro de modelos (Repeater, ListModel)

QML evalúa `model: [...]` una sola vez y no rebindea al cambiar `I18n.strings`.
Por eso **NO funciona** poner `I18n.t(...)` directo dentro del literal del model.
La técnica correcta: guardar la **clave** en el modelo y resolverla en el
**delegate**.

### Patrón `labelKey` (para `Repeater { model: [...] }`)

Antes:
```qml
Repeater {
    model: [
        { lbl: "Ajustes",       file: "settings.svg" },
        { lbl: "Notificaciones", file: "notifications.svg" }
    ]
    delegate: Item {
        required property var modelData
        Text { text: modelData.lbl }   // ❌ no rebindea
    }
}
```

Después:
```qml
Repeater {
    model: [
        { labelKey: "designs.icons.settings",      file: "settings.svg" },
        { labelKey: "designs.icons.notifications", file: "notifications.svg" }
    ]
    delegate: Item {
        required property var modelData
        Text { text: I18n.t(modelData.labelKey) }   // ✅ rebindea
    }
}
```

### Patrón `titleKey`/`subKey` (para `ListModel`)

`ListModel` solo acepta strings/números/bools en `ListElement`. La técnica:

```qml
model: ListModel {
    ListElement {
        icon: "bluetooth.svg"
        titleKey: "designs.list.bluetooth_title"
        subKey:   "designs.list.bluetooth_sub"
    }
    // …
}

delegate: Item {
    id: listItem
    required property string icon
    required property string titleKey
    required property string subKey

    // Resolución reactiva: cuando cambia el idioma, estas readonly
    // properties se reevalúan automáticamente.
    readonly property string title: I18n.t(titleKey)
    readonly property string sub:   I18n.t(subKey)

    Text { text: listItem.title }
    Text { text: listItem.sub }
}
```

> Bonus: si después usás `listItem.title` en un tooltip o en otro lado,
> ya queda reactivo solo (`readonly property` rebindea automáticamente).

---

## 5. Strings en schemas de Singletons (config dinámica)

Si tu singleton expone un schema (`readonly property var schema: [{ key, label, comment, ... }]`)
y la UI lo renderiza, los `label`/`comment` se pueden poner directamente con
`I18n.t(...)` — el binding del `readonly property var schema` reevalúa cuando
cambia `I18n.strings`:

```qml
readonly property var schema: [
    { key: "barStyle", type: "enum",
      label:   I18n.t("bar.style.title"),
      comment: I18n.t("bar.style.comment"),
      values:  ["pills", "bar", "bar-curved"],
      labels:  [I18n.t("bar.style.label_pills"),
                I18n.t("bar.style.label_bar"),
                I18n.t("bar.style.label_curved")] }
]
```

(Para arrays de labels indexados por valor, sí podés meter `I18n.t()` directo
porque el binding del schema completo se reevalúa.)

---

## 6. Casos especiales

| Caso | Cómo |
|------|------|
| Días/meses (arrays) | `I18n.tArr("common.calendar.days_long")` |
| String con `\n` | Conservar `\n` en el JSON: `"hint": "Linea 1\nLinea 2"` |
| String con `…` (puntos suspensivos) | Usar U+2026 `…`, no `...`, por consistencia |
| Headers en MAYÚSCULAS (`REGION`, `TIMEZONE`) | Mantenelos en mayúsculas en cada idioma — son etiquetas estilizadas, no oraciones |
| Texto con icono adyacente (Row) | El `Text { text: I18n.t(...) }` queda igual; el icono no se traduce |
| Fallback en runtime | `I18n.t("foo.bar", "Texto por defecto")` para cubrir el caso |

---

## 7. Verificar tu cambio

```sh
# 1. JSON sintácticamente válido en TODOS los idiomas
for f in languages/*/<tu_categoría>.json; do jq . "$f" > /dev/null || echo "ROTO: $f"; done

# 2. Cargar el shell (o tu `qs -p` standalone) y observar:
qs ipc call shell reload

# Si ves la clave cruda ("designs.foo.bar") en la UI → falta en es Y en en.
# Si ves la versión inglesa con idioma activo en español → falta solo en es.

# 3. Hot-reload: editá tu JSON y mirá la UI cambiar sin reiniciar.
```

---

## 8. Checklist final antes de commit

- [ ] Cada string visible pasa por `I18n.t(...)` (sin literales hardcoded)
- [ ] Claves nuevas presentes en `es/` Y `en/`
- [ ] Models con strings usan `labelKey` / `titleKey` / `subKey`
- [ ] JSON válidos (`jq .` no rompe)
- [ ] El shell carga sin warnings de `I18n` ni claves crudas visibles
- [ ] Si agregaste categoría nueva: `I18n.qml`, `TRANSLATORS_GUIDE.md` y
      `_template/` actualizados

---

## Referencia rápida (cheat sheet)

```qml
import "."   // habilita I18n + Theme

// Simple
Text { text: I18n.t("common.actions.apply") }

// Con fallback custom
Text { text: I18n.t("module.key", "Texto por defecto") }

// Array (días, meses…)
property var days: I18n.tArr("common.calendar.days_long")

// Model + delegate
Repeater {
    model: [{ labelKey: "module.opt_a" }, { labelKey: "module.opt_b" }]
    delegate: Text { required property var modelData; text: I18n.t(modelData.labelKey) }
}

// Cambiar idioma desde código
I18n.setLanguage("pt")   // reescribe config/i18n.conf, todos los procesos rebindean

// Estado actual
I18n.currentLanguage       // "es", "en", "pt"…
I18n.availableLanguages    // array desde meta.json
```
