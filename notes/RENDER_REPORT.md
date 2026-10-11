# RENDER_REPORT.md — F1: Prueba de componentes Markdown

Nota de prueba: `~/Documentos/notes/Prueba de componentes Markdown.md` (fuera del repo, no se commitea).
Método: `node` con el mismo `loadModule` de `notes/tests/run.js` sobre `MarkdownParser.js`, `BlockModel.js`, `Inline.js` + lectura de los `Block*.qml`. **UI no verificada visualmente** (entorno sin display para `qs` + `grim`; no se afirma nada visual sin evidencia).

Leyenda: OK = verificado en código/tests · PROBLEMA = bug confirmado · NO VERIFICADO = requiere UI.

## Bloques (BlockModel.splitBlocks, round-trip `join==md` OK, 71 bloques, 4426 bytes)

| Construcción | Esperado | Real | Estado | Responsable |
|---|---|---|---|---|
| Frontmatter `---` + title/tags/created | `parseNote` lo extrae, editor lo oculta | `parseNote` OK (título, tags, created, 4 assets). `splitBlocks` crudo lo ve como `hr+paragraph+hr`; en la app no llega al editor porque `NoteEditorModal` usa `MD.getCleanBody()` | OK | `MarkdownParser.js: parseNote/getCleanBody`, `NoteEditorModal.qml: onNoteDataChanged` |
| H1–H6 (`#`…`######`) | 6 niveles como `heading` | 6× `heading` OK (`_parseNextBlock` regex `#{1,6}`). Solo `# ` (H1) deriva título; H2–H6 caen a basename (diseño de `_deriveTitle`) | OK | `BlockModel.js: _parseNextBlock`, `BlockHeading.qml` (H1 `Title+8` … H6 `Caption+1`, todo por `EditorMetrics.fs`) |
| `## Título con **negrita** y [link]` | heading con inline | heading OK; `inlineToHtml` renderiza `<b>` + `<a>` | OK | `BlockHeading.qml`, `Inline.js: inlineToHtml` |
| Listas `-`,`*`,`+` | un bloque `list` | 1 bloque `list` con las 3 viñetas | OK | `BlockModel.js: _consumeListBlock`, `BlockList.qml` |
| Ordenadas `1.` + inicio en `5.` | `list` ordenada | 1 bloque `list` OK | OK | idem |
| Tareas `- [ ]/- [x]/- [X]` | `list` tareas | 1 bloque `list` OK | OK | `ListParser.js`, `BlockList.qml` |
| Anidadas 3 niveles | un bloque `list` | 1 bloque `list` OK | OK | `ListParser.js` |
| Mezcla viñeta→ordenada→tarea | un bloque `list` | 1 bloque `list` OK | OK | `ListParser.js` |
| `- ## H2 en viñeta`, `- # H1`, `1. ### H3`, `- [ ] ##`, `* ##`, `- ## **Negrita**` | ítems con tamaño de encabezado (T31) | 1 bloque `list` OK; `inlineToHtml(text,{headingSizes})` pinta `font-size: 26px` y quita `##` (verificado en test T31) | OK | `Inline.js: inlineToHtml`, `BlockList.qml` |
| Citas simple/multilínea/anidada/con lista/con encabezado/con inline | 6 bloques `quote` | 6× `quote` OK | OK | `BlockModel.js: _consumeQuoteBlock`, `BlockQuote.qml` |
| Código con lenguaje / sin lenguaje / python / línea larga / backticks adentro | 5 bloques `code` | 5× `code` OK; fence ```/~~~ con o sin lang | OK | `BlockModel.js: _consumeFenceBlock`, `BlockCode.qml` (`EditorMetrics.fs`, scroll horizontal) |
| Código indentado bajo ítem de lista | 1 bloque `code` separado | `list` + `code` separados (el fence indentado se parte del ítem). No se pierde contenido (round-trip OK) | OK (comportamiento a conocer) | `BlockModel.js` |
| Tablas simple/alineaciones/inline/vacías/ancha 6 col/pipe escapado `\|` | 5 bloques `table` | 5× `table` OK | OK | `TableParser.js`, `BlockTable.qml` |
| HR `---`,`***`,`___`, pegadas | bloques `hr` | 6× `hr` OK (incluye `---` pegado a texto) | OK | `BlockModel.js: _isHrLine`, `BlockHr.qml` |
| Imágenes relativa/remota/inexistente/en lista | `image` / lista con `![]` | 3× `image` + lista con imagen OK; `parseNote.assets` = 4 rutas; `BlockImage` muestra `broken-image.svg` + `notes.image_load_error` si falla | OK | `BlockModel.js: _isImageLine`, `BlockImage.qml:195-220` |
| Tildes/ñ/emoji, párrafo sin espacios, HTML `<b>`, líneas vacías múltiples, CRLF | sin pérdida | Round-trip CRLF OK; `searchBlob` incluye `hola` (normalizado, sin acentos); HTML crudo escapado (no se interpreta) | OK | `MarkdownParser.js: normalizeSearchText/sanitizeQtHtml`, `BlockModel.js` |
| `BlockRaw` (no entendido) | 0 bloques `raw` | 0 `raw` en la nota (counts: hr 6, paragraph 13, heading 24, list 8, quote 6, code 6, table 5, image 3) | OK | `BlockModel.js` |

## Inline (Inline.inlineToHtml / highlightInHtml)

| Construcción | Esperado | Real | Estado | Responsable |
|---|---|---|---|---|
| `**b**`, `*i*`, `<u>`, `~~s~~`, `==mark==`, `` `code` ``, `[link]()`, URL pelada, `[[wiki]]`, `[[a\|b]]`, `\*escape\*` | HTML correspondiente | Todo OK (`<b>`,`<i>`,`<u>`,`<s>`,span mark, span code, `<a>`×4, escape literal) | OK | `Inline.js: inlineToHtml` |
| `***b+i***`, `**b con `code`**`, `==mark con **b**==` | combinados | OK (`<b><i>`, code-span dentro de `<b>`, `<b>` dentro de mark-span) | OK | `Inline.js` |
| `[link Hola](https://hola…)` + búsqueda `hola` | 1 resaltado, sin anidar | **PROBLEMA encontrado y arreglado**: el `searchQuery` se aplicaba 2 veces (recursión `inlineToHtml(linkText, options)` + `highlightInHtml` final) → `<span><span>Hola</span></span>`. Fix: la recursión usa copia de opts sin `searchQuery`. Test F1 agregado | OK (fix en esta rama) | `Inline.js:84-86`, `notes/tests/run.js: F1` |
| Búsqueda no toca tags/entidades, ignora acentos/mayúsculas | `href` intacto, `café`≈`cafe` | OK (tests T10 + highlight existentes) | OK | `Inline.js: highlightInHtml` |

## Tamaños/zoom (relevante F4)

Todos los `Block*.qml` pasan por `EditorMetrics` (`body/caption/title/fs()`); `BlockHeading` escala H1–H6; `BlockCode/Table/Image` usan `fs()`. La grilla (`NotesContent`) y toolbar usan `Theme.fontSize*` directo (correcto: el zoom es del contenido). `sourceCodeEditor` usa `EditorMetrics.body` (el zoom sí lo afecta).

## Pendientes / preguntas al usuario

1. (Arreglado) Doble resaltado en links — commit `notas: F1 …` en esta rama.
2. NO VERIFICADO visual: tamaños reales, tablas anchas, imágenes rotas, HR pegadas y código con línea larga se razonaron por código; falta captura con `qs` + `grim` en tu máquina.
3. Comportamiento a confirmar: fence indentado bajo viñeta se separa en bloque `code` propio (no se pierde nada, pero no queda "dentro" del ítem).

Borrables al final: la nota `Prueba de componentes Markdown.md` y este `RENDER_REPORT.md`.
