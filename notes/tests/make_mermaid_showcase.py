#!/usr/bin/env -S python3 -B
# -*- coding: utf-8 -*-
import sys
sys.dont_write_bytecode = True
import os
import shutil

SHOWCASE_CONTENT = """---
title: "Muestra Completa de Diagramas Mermaid"
created: "2026-10-26 23:00:00"
modified: "2026-10-26 23:00:00"
type: note
tags: [mermaid, diagramas, test]
---

# Muestra y Validación de Diagramas Mermaid Nativos

Esta nota reúne todas las capacidades de la Fase 1 del motor nativo de Mermaid en Quickshell, además de casos borde y ejemplos de fases futuras.

---

## 1. Diagramas de Flujo (Flowchart / Graph)

### 1.1 Direcciones y Formas Básicas (TD / TB)

```mermaid
flowchart TD
    A[Rectángulo estándar] --> B(Esquinas redondeadas)
    B --> C([Forma de estadio])
    C --> D[[Subrutina con bordes dobles]]
    D --> E[(Base de datos cilindro)]
    E --> F((Círculo simple))
    F --> G(((Doble círculo)))
```

### 1.2 Formas Geométricas Avanzadas y Decisión (LR)

```mermaid
flowchart LR
    Start([Inicio]) --> Check{¿Condición válida?}
    Check -- Sí --> Hex{{Proceso Hexagonal}}
    Check -- No --> Parallel[/Paralelogramo entrada/]
    Hex --> Trap[/Trapecio escalado\\]
    Parallel --> Asym>Etiqueta Asimétrica]
    Trap --> End([Fin])
    Asym --> End
```

### 1.3 Tipos de Aristas y Conexiones Múltiples

```mermaid
flowchart TD
    A -->|Flecha sólida con texto| B
    B ---|Línea sin flecha| C
    C -.->|Línea punteada flecha| D
    D -.-|Línea punteada sin flecha| E
    E ==>|Flecha gruesa| F
    F ===|Línea gruesa sin flecha| G
    A & B --> C & D
```

### 1.4 Subgrafos (Clusters)

```mermaid
flowchart TB
    subgraph Frontend [Capa de Usuario]
        UI[Interfaz QML] --> Store[Estado Local]
    end
    subgraph Backend [Servicios del Sistema]
        Core[NotesService] --> DB[(Disco Local)]
    end
    Store --> Core
```

---

## 2. Diagramas de Secuencia (Sequence Diagram)

```mermaid
sequenceDiagram
    autonumber
    actor Usuario
    participant Modal as NoteEditorModal
    participant Editor as BlockEditor
    participant Parser as MermaidParser

    Usuario->>Modal: Clic en nuevo diagrama
    Modal->>Editor: Insertar bloque mermaid
    Editor->>Parser: Parsear texto
    Parser-->>Editor: Retornar AST
    Note over Editor: Renderizar Shapes vectoriales
    Editor-->>Usuario: Vista previa interactiva
```

---

## 3. Gráficos de Torta (Pie Chart)

```mermaid
pie title Distribución de Formatos de Notas
    "Markdown (.md)" : 65
    "Texto plano (.txt)" : 15
    "Documentos importados" : 12
    "Borradores rápidos" : 8
```

---

## 4. Diagramas de Estado (State Diagram)

```mermaid
stateDiagram-v2
    [*] --> Reposo
    Reposo --> Editando: Clic en bloque
    Editando --> Validando: Modificar código
    Validando --> Editando: Error de sintaxis
    Validando --> Reposo: Ctrl+Enter /<br/>Confirmar
    Reposo --> [*]: Cerrar nota
```

---

## 5. Detección de Fases Futuras (Aviso de Próximamente)

### 5.1 Diagrama de Clases (Fase 2)

```mermaid
classDiagram
    class BlockMermaid {
        +String raw
        +Boolean isEditing
        +render()
    }
```

### 5.2 Git Graph (Fase 3)

```mermaid
gitGraph
    commit
    branch feature/mermaid
    checkout feature/mermaid
    commit
    checkout main
    merge feature/mermaid
```

---

## 6. Casos Borde y Robustez

### 6.1 Manejo de Caracteres Especiales y HTML Seguro

```mermaid
flowchart LR
    A["Texto con <br/> salto de línea"] --> B["Comillas &quot;escapadas&quot;"]
    B --> C["Caracteres: <>&'#9829; ♥"]
```

### 6.2 Diagrama Vacío

```mermaid
flowchart TD
```
"""

def main():
    repo_tests = os.path.dirname(os.path.abspath(__file__))
    showcase_path = os.path.join(repo_tests, "mermaid_showcase.md")
    
    with open(showcase_path, "w", encoding="utf-8") as f:
        f.write(SHOWCASE_CONTENT)
    print(f"  ✓ Archivo de prueba creado en repo: {showcase_path}")

    # Copiar a Documentos/notes/ si existe
    home = os.path.expanduser("~")
    notes_dir = os.path.join(home, "Documentos", "notes")
    if not os.path.isdir(notes_dir):
        notes_dir = os.path.join(home, "Documents", "notes")
    
    if os.path.isdir(notes_dir):
        target_note = os.path.join(notes_dir, "mermaid_showcase.md")
        with open(target_note, "w", encoding="utf-8") as f:
            f.write(SHOWCASE_CONTENT)
        print(f"  ✓ Copiado a directorio de notas del usuario: {target_note}")

if __name__ == "__main__":
    main()
