#!/usr/bin/env python3
"""Emite atajos como un teclado real de uinput.

wtype manda los eventos con su propio keymap y su propia numeracion de
keycodes (el primer keysym siempre es el keycode 1). Hyprland resuelve los
atajos con el keymap del compositor, asi que `wtype -M logo -k t` le llega
como SUPER+Escape y el bind no se dispara. El cliente enfocado si recibe el
keymap de wtype, por eso escribir funciona igual.

Este helper crea un teclado uinput (lo mismo que ve un teclado fisico) y
recibe por stdin una linea por atajo:

    125 20        -> SUPER+T
    56 15         -> ALT+Tab
    125 39        -> SUPER+Ñ (keycode fisico de la tecla Ñ en es)

El ultimo keycode es la tecla; los anteriores se mantienen presionados y se
sueltan en orden inverso. No interpreta nombres ni layouts: el compositor
resuelve el keycode con el layout activo, igual que con el teclado real.
"""

import ctypes
import signal
import sys
import time

from evdev import UInput, ecodes

# Si Quickshell muere sin cerrar stdin, el helper no queda vivo para siempre.
PR_SET_PDEATHSIG = 1
try:
    ctypes.CDLL("libc.so.6", use_errno=True).prctl(PR_SET_PDEATHSIG, signal.SIGTERM)
except Exception:
    pass

# Todas las teclas con nombre. El dispositivo tiene que anunciar cualquier
# tecla que se pueda combinar; si falta, el kernel rechaza el evento.
KEY_CODES = [code for code in sorted(ecodes.KEY) if code > 0 and code < ecodes.KEY_MAX]

# Pausas cortas: Hyprland necesita ver el modificador antes de la tecla, pero
# no hace falta esperar entre atajos consecutivos.
PRESS_DELAY = 0.02
TAP_DELAY = 0.03
RELEASE_DELAY = 0.015


def release_all(ui, pressed):
    for code in reversed(pressed):
        ui.write(ecodes.EV_KEY, code, 0)
        ui.syn()
    pressed.clear()


def main():
    try:
        ui = UInput(
            {ecodes.EV_KEY: KEY_CODES},
            name="gruv-lidia on-screen keyboard",
            version=1,
        )
    except Exception as exc:
        print(f"uinput: no se pudo crear el teclado: {exc}", file=sys.stderr, flush=True)
        return 2

    # libinput/Hyprland tardan unos milisegundos en dar de alta el dispositivo.
    time.sleep(0.35)
    print("ready", flush=True)

    pressed = []
    try:
        for line in sys.stdin:
            codes = []
            for token in line.split():
                try:
                    code = int(token)
                except ValueError:
                    continue
                if code > 0:
                    codes.append(code)
            if not codes:
                continue

            for code in codes[:-1]:
                ui.write(ecodes.EV_KEY, code, 1)
                ui.syn()
                pressed.append(code)
                time.sleep(PRESS_DELAY)

            ui.write(ecodes.EV_KEY, codes[-1], 1)
            ui.syn()
            time.sleep(TAP_DELAY)
            ui.write(ecodes.EV_KEY, codes[-1], 0)
            ui.syn()
            time.sleep(RELEASE_DELAY)

            release_all(ui, pressed)
    finally:
        release_all(ui, pressed)
        ui.close()

    return 0


if __name__ == "__main__":
    sys.exit(main())
