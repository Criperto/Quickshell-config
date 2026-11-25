# Quickshell — Guía para traductores

Esta carpeta contiene los catálogos de strings de la UI de Quickshell. Cada
subcarpeta `<código>/` es un idioma identificado por su código ISO 639-1
(`es`, `en`, `pt`, `de`, `fr`, `ja`, `it`, `zh`...).

> English: this is the translations directory. Copy `_template/`, rename it
> to the ISO 639-1 code of the target language, translate string values only,
> add an entry in `meta.json`, reload the shell (`qs-reload`).

---

## 1. Cómo agregar un idioma nuevo (humano)

1. Copiá la carpeta `_template/` y renombrala al código ISO. Ej:
   ```sh
   cp -r _template pt
   ```
2. Editá cada `.json` y traducí solo los **valores string** (lo que está a
   la derecha del `:`). **NO modifiques las claves** (lo de la izquierda).
3. Agregá tu idioma a `meta.json`:
   ```json
   { "code": "pt", "name": "Português", "nameEn": "Portuguese", "author": "tu_nombre" }
   ```
4. Recargá el shell:
   ```sh
   qs-reload
   ```
5. Abrí Config → Sistema → Idioma, elegí el nuevo idioma y aplicá.

---

## 2. Cómo agregar un idioma nuevo (IA)

Pasale a la IA esta carpeta entera (o al menos `languages/en/` + `meta.json`
+ este documento) con el siguiente prompt:

> Tomá la carpeta `languages/en/` como referencia. Generá una carpeta
> `languages/<código>/` con los mismos archivos JSON y mismas claves,
> traduciendo solo los valores string al idioma `<nombre>`.
> Reglas:
> 1. **No modifiques claves.** Solo traducí los valores string.
> 2. Conservá los placeholders `{var}` literales si aparecen (v1 no los usa,
>    pero versiones futuras pueden).
> 3. Conservá los caracteres especiales propios del idioma destino
>    (acentos, diéresis, ñ, ç, ß, kanji, hangul, etc).
> 4. Si una clave es ambigua (ej `common.actions.close`), priorizá la
>    traducción corta estándar usada en sistemas operativos del idioma.
> 5. Conservá los **arrays** como arrays (ej `common.calendar.days_long` es
>    una lista de 7 elementos en orden Domingo→Sábado / Sunday→Saturday).
> 6. Devolveme los archivos nuevos + la entrada actualizada de `meta.json`.

### 2.1 Reglas para la IA durante el desarrollo de una funcionalidad/app

Cuando una IA esté desarrollando o modificando una aplicación o componente en este repositorio, debe seguir estas instrucciones estrictamente:

1. **Traducciones mínimas en desarrollo activo**: Durante la fase de desarrollo e iteración, la IA **solo** debe generar o actualizar las traducciones en:
   - `languages/es_es/` (Español de España)
   - `languages/es_ar/` (Español de Argentina / Latinoamérica)
   - `languages/en/` (Inglés)
   - `languages/_template/` (Plantilla de referencia)
   No debe modificar ni generar traducciones para los demás idiomas (`pt`, `de`, `fr`, `ja`, `it`, `zh`, etc.) en esta etapa. Esto evita generar commits ruidosos y traducciones incompletas o incorrectas antes de que el diseño esté consolidado.
2. **Recordatorio de traducción final**: Cuando la IA considere que el desarrollo está completamente terminado y listo para producción, debe **recordar explícitamente al usuario en su respuesta final** que es necesario traducir las nuevas claves agregadas a los idiomas faltantes.
3. **Ejecución y corrección mediante el script de comprobación**: Al realizar la traducción de los idiomas faltantes (o al finalizar cualquier tarea de traducción masiva), la IA debe **ejecutar obligatoriamente el script de comprobación `./languages/check_translations.py`**. Si este script detecta que falta algún idioma, archivo o clave de traducción, la IA debe generar y aplicar inmediatamente esas traducciones faltantes hasta que la comprobación sea 100% exitosa.

### 2.2 Automatización para IA: Actualización masiva atómica con Python inline (Ahorro de Tokens y Tool Calls)

> [!TIP]
> **Para agentes e IAs (Antigravity, Claude, ChatGPT, Cursor, etc.):**
> **NUNCA** uses llamadas de herramientas archivo por archivo (`replace_file_content`, `edit_file`, o lecturas individuales) para actualizar los idiomas (`es_es`, `es_ar`, `en`, `de`, `fr`, `ja`, `pt`, `ru`, `zh` y `_template`). Hacer llamadas individuales consume decenas de miles de tokens de contexto, agota los límites de llamadas y puede provocar desincronizaciones o errores de formato.
> 
> En su lugar, ejecutá un **único comando de terminal en Bash** con un script Python inline (`python3 -c "..."`) que cargue, aplique `.update()` y guarde atómicamente todos los archivos JSON correspondientes de una sola vez.

#### Plantilla / Ejemplo ejecutable: Inserción de claves en una sección (ej. `dock` dentro de `config.json`)

```bash
python3 -c "
import json

translations = {
    'en': {
        'macos_animation': 'macOS style animation',
        'macos_animation_comment': 'Dynamic parabolic magnification effect when hovering over icons.',
        'macos_scale': 'Maximum scale',
        'macos_scale_comment': 'Maximum magnification scale for the icon under the cursor.',
        'macos_spread': 'Wave spread',
        'macos_spread_comment': 'Number of neighboring icons affected by the magnification wave.'
    },
    'es': {
        'macos_animation': 'Animación estilo macOS',
        'macos_animation_comment': 'Efecto dinámico de magnificación parabólica al pasar el cursor sobre los iconos.',
        'macos_scale': 'Escala máxima',
        'macos_scale_comment': 'Nivel máximo de ampliación del icono bajo el cursor.',
        'macos_spread': 'Amplitud de la onda',
        'macos_spread_comment': 'Cantidad de iconos vecinos afectados por la onda de magnificación.'
    },
    'de': {
        'macos_animation': 'macOS-Stil Animation',
        'macos_animation_comment': 'Dynamischer parabolischer Vergrößerungseffekt beim Bewegen des Zeigers über Symbole.',
        'macos_scale': 'Maximale Skalierung',
        'macos_scale_comment': 'Maximale Vergrößerungsstufe des Symbols unter dem Zeiger.',
        'macos_spread': 'Wellenbreite',
        'macos_spread_comment': 'Anzahl der benachbarten Symbole, die von der Vergrößerungswelle beeinflusst werden.'
    },
    'fr': {
        'macos_animation': 'Animation style macOS',
        'macos_animation_comment': \"Effet d'agrandissement parabolique dynamique au survol des icônes.\",
        'macos_scale': 'Échelle maximale',
        'macos_scale_comment': \"Niveau maximal d'agrandissement de l'icône sous le curseur.\",
        'macos_spread': \"Étendue de l'onde\",
        'macos_spread_comment': \"Nombre d'icônes voisines affectées par l'onde d'agrandissement.\"
    },
    'ja': {
        'macos_animation': 'macOS風アニメーション',
        'macos_animation_comment': 'カーソルをアイコンに合わせたときの動的な放物線拡大効果。',
        'macos_scale': '最大拡大率',
        'macos_scale_comment': 'カーソル直下のアイコンの最大拡大倍率。',
        'macos_spread': '波の広がり',
        'macos_spread_comment': '拡大の波の影響を受ける隣接アイコンの数。'
    },
    'pt': {
        'macos_animation': 'Animação estilo macOS',
        'macos_animation_comment': 'Efeito dinâmico de ampliação parabólica ao passar o cursor sobre os ícones.',
        'macos_scale': 'Escala máxima',
        'macos_scale_comment': 'Nivel máximo de ampliação do ícone sob o cursor.',
        'macos_spread': 'Propagação da onda',
        'macos_spread_comment': 'Número de ícones vizinhos afetados pela onda de ampliação.'
    },
    'ru': {
        'macos_animation': 'Анимация в стиле macOS',
        'macos_animation_comment': 'Динамический параболический эффект увеличения при наведении курсора на значки.',
        'macos_scale': 'Максимальный масштаб',
        'macos_scale_comment': 'Максимальный уровень увеличения значка под курсором.',
        'macos_spread': 'Радиус волны',
        'macos_spread_comment': 'Количество соседних значков, затрагиваемых волной увеличения.'
    },
    'zh': {
        'macos_animation': 'macOS 风格动画',
        'macos_animation_comment': '鼠标悬停在图标上时的动态抛物线放大效果。',
        'macos_scale': '最大缩放比例',
        'macos_scale_comment': '光标下方图标的最大放大倍率。',
        'macos_spread': '波浪扩散范围',
        'macos_spread_comment': '受放大波浪影响的相邻图标数量。'
    },
    '_template': {
        'macos_animation': 'macOS style animation',
        'macos_animation_comment': 'Dynamic parabolic magnification effect when hovering over icons.',
        'macos_scale': 'Maximum scale',
        'macos_scale_comment': 'Maximum magnification scale for the icon under the cursor.',
        'macos_spread': 'Wave spread',
        'macos_spread_comment': 'Number of neighboring icons affected by the magnification wave.'
    }
}

target_file = 'config.json'
target_section = 'dock'  # o None si las claves van en la raíz del json

for lang, data in translations.items():
    path = f'languages/{lang}/{target_file}'
    with open(path, 'r', encoding='utf-8') as f:
        content = json.load(f)
    if target_section:
        if target_section not in content:
            content[target_section] = {}
        content[target_section].update(data)
    else:
        content.update(data)
    with open(path, 'w', encoding='utf-8') as f:
        json.dump(content, f, ensure_ascii=False, indent=2)
        f.write('\n')
print('✓ Todas las traducciones han sido actualizadas atómicamente.')
"
```

#### Validación inmediata posterior

Inmediatamente después de ejecutar el comando inline, correr:
```bash
python3 languages/check_translations.py
```
Si el script reporta `VALIDATION SUCCESSFUL: All languages are 100% OK!`, el proceso finalizó exitosamente en 1 solo paso y con mínimo consumo de tokens.

---

## 3. Estructura y categorización

```
languages/
├── es_es/               ← Español (España)
├── es_ar/               ← Español (Argentina / Latinoamérica)
├── en/                  ← fallback obligatorio (NO borrar nunca)
├── pt/                  ← nuevos idiomas agregados acá
├── _template/           ← plantilla en blanco para copiar
├── meta.json            ← índice de idiomas disponibles
└── TRANSLATORS_GUIDE.md ← este archivo
```

Cada idioma tiene 14 archivos:

| Archivo            | Qué contiene                                                |
|--------------------|-------------------------------------------------------------|
| `common.json`      | Strings reusados ≥2 veces (botones, auth, días, meses...)   |
| `bar.json`         | Configuración de la barra de estado                         |
| `applets.json`     | Pop-ups: privacy, recording, bluetooth, tray...             |
| `config.json`      | Toda la Config App (categorías, módulos, secciones)         |
| `lockscreen.json`  | Pantalla de bloqueo + polkit                                |
| `osd.json`         | OSDs (Caps Lock, kb layout, urgencia de notificaciones...)  |
| `overview.json`    | Overview de workspaces                                      |
| `launcher.json`    | App launcher                                                |
| `gameoverlay.json` | Overlay del modo gaming                                     |
| `wallpaper.json`   | Selector de wallpapers                                      |
| `emoji.json`       | Picker de emojis                                            |
| `wlogout.json`     | Menú de logout / lock / shutdown                            |
| `wallpaper_searcher.json` | Buscador de wallpapers online (booru / wallhaven)       |
| `designs.json`     | Demo `Designs/kitchen-sink.qml` (no UI productiva)          |

### Convención de claves
- Formato `categoría.grupo.nombre_snake_case` — ej `common.actions.apply`,
  `applets.battery.powersave`.
- Si necesitás un string nuevo, **buscá primero en `common.*`** antes de
  duplicar. Solo agregá fuera de common si es realmente específico de un área.

---

## 4. Cascada de fallback

Cuando el código pide `I18n.t("common.actions.apply")`, el resolver hace:

1. ¿Existe la clave en `<idioma_activo>/common.json`? → devuelve eso.
2. Si no, ¿existe en `en/common.json`? → devuelve eso.
3. Si tampoco, devuelve la clave cruda (`"common.actions.apply"`).

**Consecuencias prácticas:**
- Si tu idioma tiene huecos, la UI los rellena con la versión inglesa. No
  rompe nada. Útil mientras traducís de a poco.
- Si ves la clave cruda en la UI, falta en ambos `<idioma>` y `en` → reporte
  de bug.
- El idioma `en` es **obligatorio** y nunca se debe borrar.

---

## 5. Validación

Antes de hacer commit:

```sh
# JSON sintácticamente válido
for f in languages/<tu_idioma>/*.json; do jq . "$f" > /dev/null || echo "ROTO: $f"; done

# Diff de claves vs en (debería ser vacío excepto por valores diferentes)
diff <(jq -S 'paths(type=="string") | join(".")' languages/en/common.json) \
     <(jq -S 'paths(type=="string") | join(".")' languages/<tu_idioma>/common.json)
```

Si el diff no es vacío, te falta una clave o tenés una de más.

---

## 6. Placeholders e interpolación

**v1 no usa interpolación.** Todos los valores son strings planos. Si en el
futuro alguna clave contiene `{var}` (ej `"items": "{count} elementos"`), no
traduzcas la parte `{var}` — es un marcador que el código sustituye.

---

## 7. Arrays

Algunas claves son arrays en lugar de strings (ej días/meses del calendario).
Mantené el orden y la cantidad de elementos:

```json
"calendar": {
  "days_long":  ["Domingo","Lunes","Martes","Miércoles","Jueves","Viernes","Sábado"],
  "days_short_mon_first": ["LU","MA","MI","JU","VI","SA","DO"]
}
```

- `days_long` empieza en domingo (índice 0 = `getDay()` de JavaScript).
- `days_short_mon_first` empieza en lunes (formato europeo, usado en
  calendario de la Config App).
- `months_long` y `months_title` tienen 12 elementos en orden enero→diciembre.

---

## 8. Idiomas RTL (derecha a izquierda)

Fuera de scope en v1. Si tu idioma es RTL (árabe, hebreo, persa...), las
traducciones de string funcionarán pero el layout no se invierte
automáticamente. Para futuras versiones podríamos agregar
`"_meta": { "rtl": true }` en `common.json` y bindear `LayoutMirroring`
en componentes raíz.

---

## 9. Casos especiales

- **Strings con saltos de línea** (`\n`): conservalos. Ej:
  `"turn_on_hint": "Encendé el Bluetooth para ver\nlos dispositivos guardados."`
- **Strings con comillas internas escapadas** (`\"`): conservalas.
- **Tipografía**: usá puntos suspensivos `…` (U+2026) en lugar de `...` para
  consistencia visual.
- **Mayúsculas en headers**: si la versión `en` usa MAYÚSCULAS (ej `"REGION"`,
  `"TIMEZONE"`), respetalas en tu idioma — son etiquetas de sección
  estilizadas, no oraciones.

---

## 10. Reportar problemas

Si encontrás strings hardcoded sin traducir (texto en español apareciendo en
la UI cuando el idioma activo es inglés u otro), reportá:
- El archivo `.qml` donde aparece el string.
- El número de línea aproximado.
- El texto exacto que ves.

El parche típico es reemplazar `text: "Foo"` por `text: I18n.t("area.foo")` y
agregar `"foo": "Foo"` al `.json` correspondiente de cada idioma.

---

## 11. Uso desde Scripts de Shell (Bash)

También es posible utilizar el sistema de traducción desde scripts externos (como scripts de atajos o notificaciones). Para ello, disponemos del helper `i18n.sh`.

**Ejemplo de uso:**

```bash
# Cargar el helper de traducción
source ~/.config/quickshell/CripertoShell/scripts/lib/i18n.sh

# Obtener una traducción pasándole la clave correspondiente (por ejemplo, "Abrir carpeta")
OPEN_FOLDER_LABEL="$(qs_t "launcher.file_explorer.open_folder")"
echo "$OPEN_FOLDER_LABEL"
```
