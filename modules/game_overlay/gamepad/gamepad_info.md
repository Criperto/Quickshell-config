# Información del demonio Gamepad Overlay

Este demonio (`gamepad_overlay.py`) permitía traducir las entradas de un gamepad / control de juegos (como sticks y botones) en entradas de teclado (`↑`, `↓`, `←`, `→`, `Enter`, `Escape`) **exclusivamente** mientras la interfaz del Game Overlay de Quickshell estuviera abierta.

Esto te permitía navegar por los menús del Game Overlay utilizando un mando de juegos (como un control de Xbox o PlayStation).

---

## ¿Por qué se desactivó?
El script corría de forma persistente como un servicio de Systemd de usuario (`gamepad-overlay.service`). Incluso si no había ningún control conectado o si el menú no estaba abierto, el proceso de Python despertaba cada $150\text{ ms}$ para verificar la existencia de un archivo lock de estado (`~/.cache/qs-gameoverlay.lock`), lo que generaba un consumo residual pero innecesario de recursos 24/7.

---

## ¿Cómo volver a activarlo?

Si deseas volver a usar tu mando para navegar la interfaz, puedes reactivar el servicio de Systemd ejecutando el siguiente comando en tu terminal:

```bash
systemctl --user enable --now gamepad-overlay
```

Para verificar que esté corriendo correctamente:

```bash
systemctl --user status gamepad-overlay
```

Y para volver a desactivarlo si ya no lo necesitas:

```bash
systemctl --user disable --now gamepad-overlay
```
