# Scripts de prueba para Botones Personalizados (SidePanel)

Rutas portables listas para copiar en **ConfigApp → Panel lateral → Botones propios → + Nuevo botón**:

## 1. JSON dinámico (texto, subtítulo e ícono cambiantes + clic derecho)
- **Evaluación:** `auto` o `json`
- **Clic izquierdo:** `~/.config/quickshell/CripertoShell/scripts/dev/examples/custom-buttons/test-json-toggle.sh --toggle`
- **Clic derecho:** `~/.config/quickshell/CripertoShell/scripts/dev/examples/custom-buttons/test-json-toggle.sh --reset`
- **Estado:** `~/.config/quickshell/CripertoShell/scripts/dev/examples/custom-buttons/test-json-toggle.sh --status`

## 2. Exit Code puro (tipo `systemctl is-active` / `pgrep`)
- **Evaluación:** `exit_code` (o `auto`)
- **Clic izquierdo:** `~/.config/quickshell/CripertoShell/scripts/dev/examples/custom-buttons/test-exitcode-guard.sh --toggle`
- **Clic derecho:** `~/.config/quickshell/CripertoShell/scripts/dev/examples/custom-buttons/test-exitcode-guard.sh --off`
- **Estado:** `~/.config/quickshell/CripertoShell/scripts/dev/examples/custom-buttons/test-exitcode-guard.sh --status`

## 3. Texto Stdout con contador y subtítulo (2 líneas)
- **Evaluación:** `auto` (o `stdout_text`)
- **Clic izquierdo:** `~/.config/quickshell/CripertoShell/scripts/dev/examples/custom-buttons/test-stdout-counter.sh --inc`
- **Clic derecho:** `~/.config/quickshell/CripertoShell/scripts/dev/examples/custom-buttons/test-stdout-counter.sh --reset`
- **Estado:** `~/.config/quickshell/CripertoShell/scripts/dev/examples/custom-buttons/test-stdout-counter.sh --status`
