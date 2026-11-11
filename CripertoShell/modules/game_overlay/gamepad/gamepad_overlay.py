#!/usr/bin/env -S python3 -B
"""
gamepad_overlay.py — Traduce entradas de gamepad a teclado mientras el game overlay esté abierto.

Detección de estado: ~/.cache/qs-gameoverlay.lock
  - Archivo existe  → overlay abierto  → grab del gamepad, emitir teclas
  - Archivo ausente → overlay cerrado  → ungrab, el juego recibe los botones normalmente

Mapeo de botones:
  D-pad / Stick izq  →  ↑ ↓ ← →
  A  / Cruz          →  Enter
  B  / Círculo       →  Escape
  Y  / Triángulo     →  Shift+Enter  (toggle reordenamiento de íconos)

Permisos necesarios:
  sudo usermod -aG input,uinput $USER   (y reiniciar sesión)
  echo 'KERNEL=="uinput", GROUP="uinput", MODE="0660"' | sudo tee /etc/udev/rules.d/99-uinput.rules
  sudo udevadm control --reload-rules && sudo udevadm trigger
"""

import sys
sys.dont_write_bytecode = True

import os
import sys
import time
import select
import signal
import evdev
from evdev import UInput, ecodes as e

# ── Config ──────────────────────────────────────────────────────────────────
LOCK_FILE      = os.path.expanduser("~/.cache/qs-gameoverlay.lock")
POLL_INTERVAL  = 0.15   # segundos entre checks del lock cuando overlay está cerrado
STICK_THRESHOLD = 0.45  # fracción del rango máximo para activar una dirección
REPEAT_DELAY   = 0.40   # segundos antes de repetición automática al mantener presionado
REPEAT_RATE    = 0.12   # segundos entre repeticiones

# ── Mapeo de botones simples ─────────────────────────────────────────────────
BUTTON_MAP: dict[int, int] = {
    e.BTN_DPAD_UP:    e.KEY_UP,
    e.BTN_DPAD_DOWN:  e.KEY_DOWN,
    e.BTN_DPAD_LEFT:  e.KEY_LEFT,
    e.BTN_DPAD_RIGHT: e.KEY_RIGHT,
    e.BTN_SOUTH:      e.KEY_ENTER,   # A / Cruz
    e.BTN_EAST:       e.KEY_ESCAPE,  # B / Círculo
}

BTN_SHIFT_ENTER = e.BTN_NORTH  # Y / Triángulo → Shift+Enter

# Capacidades del dispositivo virtual
UINPUT_CAPS = {
    e.EV_KEY: [
        e.KEY_UP, e.KEY_DOWN, e.KEY_LEFT, e.KEY_RIGHT,
        e.KEY_ENTER, e.KEY_ESCAPE, e.KEY_LEFTSHIFT,
    ]
}


# ── Helpers de emisión ───────────────────────────────────────────────────────
def emit(ui: UInput, key: int, value: int) -> None:
    """Emite una tecla. value: 1=press, 0=release, 2=repeat."""
    ui.write(e.EV_KEY, key, value)
    ui.syn()


def emit_shift_enter(ui: UInput, value: int) -> None:
    """Coordina Shift+Enter como un solo gesto."""
    if value == 1:  # press
        ui.write(e.EV_KEY, e.KEY_LEFTSHIFT, 1); ui.syn()
        ui.write(e.EV_KEY, e.KEY_ENTER,     1); ui.syn()
    else:           # release
        ui.write(e.EV_KEY, e.KEY_ENTER,     0); ui.syn()
        ui.write(e.EV_KEY, e.KEY_LEFTSHIFT, 0); ui.syn()


# ── Detección del gamepad ────────────────────────────────────────────────────
def find_gamepad() -> evdev.InputDevice | None:
    """Devuelve el primer dispositivo con BTN_SOUTH (botón A/Cruz)."""
    for path in evdev.list_devices():
        try:
            dev = evdev.InputDevice(path)
            caps = dev.capabilities()
            if e.EV_KEY in caps and e.BTN_SOUTH in caps[e.EV_KEY]:
                return dev
        except (PermissionError, OSError):
            continue
    return None


# ── Loop principal ───────────────────────────────────────────────────────────
def main() -> None:
    ui = UInput(UINPUT_CAPS, name="gameoverlay-kbd", version=0x3)

    gamepad: evdev.InputDevice | None = None
    grabbed = False

    # Estado analógico del stick izquierdo: -1 / 0 / 1 por eje
    stick = {"x": 0, "y": 0}
    # Rango máximo por eje (se llena al hacer grab)
    axis_max: dict[int, int] = {}

    overlay_was_open = False
    running = True

    def shutdown(sig, frame):
        nonlocal running
        running = False

    signal.signal(signal.SIGTERM, shutdown)
    signal.signal(signal.SIGINT,  shutdown)

    def grab_gamepad():
        nonlocal gamepad, grabbed, axis_max
        axis_max = {}
        dev = find_gamepad()
        if not dev:
            print("[gamepad] No se encontró gamepad.", flush=True)
            return
        # Leer rangos de los ejes antes del grab
        for axis, info in dev.capabilities().get(e.EV_ABS, []):
            rng = max(abs(info.min), abs(info.max))
            axis_max[axis] = rng if rng > 0 else 32767
        try:
            dev.grab()
        except OSError as ex:
            print(f"[gamepad] No se pudo hacer grab: {ex}", flush=True)
            dev.close()
            return
        gamepad = dev
        grabbed = True
        print(f"[gamepad] Grabbing '{gamepad.name}'", flush=True)

    def release_gamepad():
        nonlocal gamepad, grabbed, stick
        if grabbed and gamepad:
            # Soltar teclas analógicas que pudieran estar presionadas
            if stick["x"] == -1: emit(ui, e.KEY_LEFT,  0)
            if stick["x"] ==  1: emit(ui, e.KEY_RIGHT, 0)
            if stick["y"] == -1: emit(ui, e.KEY_UP,    0)
            if stick["y"] ==  1: emit(ui, e.KEY_DOWN,  0)
            stick.update({"x": 0, "y": 0})
            try:
                gamepad.ungrab()
            except OSError:
                pass
            gamepad.close()
        gamepad = None
        grabbed = False
        print("[gamepad] Gamepad liberado.", flush=True)

    print(f"[gamepad] Esperando overlay ({LOCK_FILE})…", flush=True)

    while running:
        overlay_open = os.path.exists(LOCK_FILE)

        # ── Transiciones de estado ──────────────────────────────────────────
        if overlay_open and not overlay_was_open:
            print("[gamepad] Overlay abierto.", flush=True)
            grab_gamepad()
            overlay_was_open = True

        elif not overlay_open and overlay_was_open:
            print("[gamepad] Overlay cerrado.", flush=True)
            release_gamepad()
            overlay_was_open = False

        # ── Procesar eventos del gamepad ────────────────────────────────────
        if overlay_open and gamepad and grabbed:
            try:
                ready, _, _ = select.select([gamepad.fd], [], [], POLL_INTERVAL)
            except (OSError, ValueError):
                print("[gamepad] Gamepad desconectado.", flush=True)
                release_gamepad()
                overlay_was_open = False
                continue

            if not ready:
                continue  # timeout → volver a chequear lock

            try:
                events = gamepad.read()
            except OSError:
                print("[gamepad] Error al leer gamepad.", flush=True)
                release_gamepad()
                overlay_was_open = False
                continue

            for ev in events:
                # ── Botones digitales ──────────────────────────────────────
                if ev.type == e.EV_KEY:
                    if ev.value not in (0, 1):  # ignorar auto-repeat del kernel
                        continue

                    if ev.code == BTN_SHIFT_ENTER:
                        emit_shift_enter(ui, ev.value)

                    elif ev.code in BUTTON_MAP:
                        emit(ui, BUTTON_MAP[ev.code], ev.value)

                # ── Stick analógico izquierdo ──────────────────────────────
                elif ev.type == e.EV_ABS:
                    rng = axis_max.get(ev.code, 32767)
                    ratio = ev.value / rng if rng else 0.0

                    if ev.code == e.ABS_X:
                        new = -1 if ratio < -STICK_THRESHOLD else (1 if ratio > STICK_THRESHOLD else 0)
                        if new != stick["x"]:
                            if stick["x"] == -1: emit(ui, e.KEY_LEFT,  0)
                            if stick["x"] ==  1: emit(ui, e.KEY_RIGHT, 0)
                            if new == -1:        emit(ui, e.KEY_LEFT,  1)
                            if new ==  1:        emit(ui, e.KEY_RIGHT, 1)
                            stick["x"] = new

                    elif ev.code == e.ABS_Y:
                        new = -1 if ratio < -STICK_THRESHOLD else (1 if ratio > STICK_THRESHOLD else 0)
                        if new != stick["y"]:
                            if stick["y"] == -1: emit(ui, e.KEY_UP,   0)
                            if stick["y"] ==  1: emit(ui, e.KEY_DOWN, 0)
                            if new == -1:        emit(ui, e.KEY_UP,   1)
                            if new ==  1:        emit(ui, e.KEY_DOWN, 1)
                            stick["y"] = new
        else:
            time.sleep(POLL_INTERVAL)

    # ── Limpieza al salir ───────────────────────────────────────────────────
    release_gamepad()
    ui.close()
    print("[gamepad] Saliendo.", flush=True)


if __name__ == "__main__":
    main()
