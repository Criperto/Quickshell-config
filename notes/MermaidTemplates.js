// notes/MermaidTemplates.js
// Plantillas predefinidas para la inserción rápida de diagramas Mermaid

var TEMPLATES = {
    flowchart: "```mermaid\nflowchart TD\n    A[Inicio] --> B{¿Es válido?}\n    B -- Sí --> C[Procesar]\n    B -- No --> D[Error]\n    C --> E([Fin])\n    D --> E\n```",
    sequence: "```mermaid\nsequenceDiagram\n    autonumber\n    actor Usuario\n    participant App as Aplicación\n    participant Servidor\n    Usuario->>App: Solicitar datos\n    App->>Servidor: GET /api/recursos\n    Servidor-->>App: 200 OK (JSON)\n    App-->>Usuario: Mostrar resultado\n```",
    pie: "```mermaid\npie title Distribución del Proyecto\n    \"Desarrollo\" : 45\n    \"Diseño UX/UI\" : 25\n    \"Testing & QA\" : 20\n    \"Documentación\" : 10\n```",
    state: "```mermaid\nstateDiagram-v2\n    [*] --> Reposo\n    Reposo --> Activo : Iniciar\n    state Activo {\n        [*] --> Procesando\n        Procesando --> Completado : Éxito\n    }\n    Activo --> Reposo : Detener\n    Completado --> [*]\n```",
    classDiagram: "```mermaid\nclassDiagram\n    direction LR\n    class Animal {\n        +int edad\n        +String genero\n        +respirar()\n    }\n    class Pato {\n        +String colorPico\n        +nadar()\n        +graznar()\n    }\n    Animal <|-- Pato : hereda\n```",
    erDiagram: "```mermaid\nerDiagram\n    CLIENTE ||--o{ PEDIDO : realiza\n    PEDIDO ||--|{ ITEM : contiene\n    CLIENTE {\n        string nombre\n        int id PK\n    }\n    PEDIDO {\n        int numero PK\n        int clienteId FK\n    }\n```",
    gantt: "```mermaid\ngantt\n    title Cronograma de Proyecto\n    dateFormat YYYY-MM-DD\n    section Desarrollo\n        Planificación :done, t1, 2026-10-01, 3d\n        Prototipo     :active, t2, after t1, 5d\n        Lanzamiento   :milestone, m1, after t2, 0d\n```",
    timeline: "```mermaid\ntimeline\n    title Cronología de Hitos\n    section 2024\n        Q1 : Inicio del proyecto\n        Q2 : Versión Alfa\n    section 2025\n        Q1 : Versión Estable\n```",
    mindmap: "```mermaid\nmindmap\n  root((Idea Principal))\n    Concepto A\n      Detalle 1\n      Detalle 2\n    Concepto B\n      Detalle 3\n```"
};

function getTemplate(key) {
    if (TEMPLATES[key]) {
        return TEMPLATES[key];
    }
    return TEMPLATES.flowchart;
}

function getTemplateList() {
    return [
        { id: "flowchart", labelKey: "notes.mermaid.template.flow", defaultLabel: "Diagrama de Flujo (Flowchart)", icon: "diagram" },
        { id: "sequence", labelKey: "notes.mermaid.template.sequence", defaultLabel: "Diagrama de Secuencia", icon: "skip-forward" },
        { id: "pie", labelKey: "notes.mermaid.template.pie", defaultLabel: "Gráfico Circular (Pie Chart)", icon: "chart-line" },
        { id: "state", labelKey: "notes.mermaid.template.state", defaultLabel: "Diagrama de Estados", icon: "activity" },
        { id: "classDiagram", labelKey: "notes.mermaid.template.class", defaultLabel: "Diagrama de Clases (UML)", icon: "code" },
        { id: "erDiagram", labelKey: "notes.mermaid.template.er", defaultLabel: "Diagrama Entidad-Relación (ER)", icon: "grid" },
        { id: "gantt", labelKey: "notes.mermaid.template.gantt", defaultLabel: "Diagrama de Gantt", icon: "calendar" },
        { id: "timeline", labelKey: "notes.mermaid.template.timeline", defaultLabel: "Línea de Tiempo (Timeline)", icon: "clock" },
        { id: "mindmap", labelKey: "notes.mermaid.template.mindmap", defaultLabel: "Mapa Mental (Mindmap)", icon: "diagram" }
    ];
}
