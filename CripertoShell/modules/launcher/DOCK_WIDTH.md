# Dock Width Configuration (`widthMode` / `fixedSize`)

El tamaño longitudinal del Dock (ancho cuando está en `top`/`bottom`, alto cuando está en `left`/`right`) se configura en `~/.config/cripertoshell/dock.conf` mediante `widthMode` y `fixedSize`.

## Valores válidos para `fixedSize`

- **`max`**: ocupa toda la resolución disponible del monitor en ese eje (ej. `1680` px en un monitor `1680x1050` horizontal). En posiciones verticales (`left`/`right`) descuenta automáticamente la altura ocupada por `MainPanel` cuando está visible para nunca superponerse.
- **`max-gap`** o **`max-gaps`** *(por defecto)*: igual que `max`, pero descontando los píxeles de `gapsOut` de Hyprland (y la alineación respecto a `MainPanel` al estilo de `SidePanel`) en ambos extremos para coincidir exactamente con los bordes de las ventanas tiled.
- **`<px>-gap`** o **`<px>-gaps`** (ej. `1680-gap`, `1680-gaps`): toma `<px>` y le resta el gap exterior de ventanas (`2 * gapsOut`), limitado siempre al máximo disponible del monitor.
- **`<px>`** (ej. `1200`): tamaño fijo exacto en píxeles, acotado entre `200` y el máximo disponible del monitor.

## Modo Dinámico (`widthMode = dynamic`)

En modo `dynamic` (por defecto), el Dock ajusta su longitud al contenido de sus íconos y toma `max-gap` como límite máximo por defecto.
