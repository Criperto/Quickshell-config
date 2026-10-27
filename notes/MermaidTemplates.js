// notes/MermaidTemplates.js
// Plantillas predefinidas para la inserción rápida de diagramas Mermaid

var TEMPLATES = {
    flowchart: "```mermaid\nflowchart TD\n    A[Inicio] --> B{¿Es válido?}\n    B -- Sí --> C[Procesar]\n    B -- No --> D[Error]\n    C --> E([Fin])\n    D --> E\n```",
    sequence: "```mermaid\nsequenceDiagram\n    autonumber\n    actor Usuario\n    participant App as Aplicación\n    participant Servidor\n    Usuario->>App: Solicitar datos\n    App->>Servidor: GET /api/recursos\n    Servidor-->>App: 200 OK (JSON)\n    App-->>Usuario: Mostrar resultado\n```",
    pie: "```mermaid\npie title Distribución del Proyecto\n    \"Desarrollo\" : 45\n    \"Diseño UX/UI\" : 25\n    \"Testing & QA\" : 20\n    \"Documentación\" : 10\n```",
    state: "```mermaid\nstateDiagram-v2\n    [*] --> Reposo\n    Reposo --> Activo : Iniciar\n    state Activo {\n        [*] --> Procesando\n        Procesando --> Completado : Éxito\n    }\n    Activo --> Reposo : Detener\n    Completado --> [*]\n```"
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
        { id: "state", labelKey: "notes.mermaid.template.state", defaultLabel: "Diagrama de Estados", icon: "activity" }
    ];
}
