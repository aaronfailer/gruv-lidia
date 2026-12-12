#!/usr/bin/env python3
# Lightbar del DualShock 4: aplica y recuerda el color elegido.
#
# Por que existe:
#   El driver hid-playstation guarda el color del jugador en
#   /sys/class/leds/<input>:red|green|blue (jugador 1 = azul 0,0,64) y lo
#   manda al mando cuando cambia. Pero los clones DS4 v2 (MAC localmente
#   administrada) pueden quedar en blanco si otro proceso manda un output
#   report que no trae el color (p.ej. los reportes de audio de padspeaker) y
#   el kernel no reenvia el color por su cuenta. Resultado: sysfs dice azul,
#   el mando sigue blanco.
#
# Que hace:
#   1) Si puede, escribe el color en sysfs. Eso deja al kernel sincronizado:
#      el driver reenvia ESE color junto con cada vibracion, asi que el rumble
#      ya no revierte el color elegido. Requiere la regla udev
#      scripts/99-playstation-leds.rules (grupo input con escritura).
#   2) Ademas manda el output report 0x11 por el hidraw del mando, para que el
#      cambio se vea al instante y para que siga funcionando aunque la regla
#      udev no este instalada.
#
# Prioridad del color:
#   --rgb R,G,B  >  color guardado (~/.config/quickshell/lightbar-color.conf)
#                >  lo que diga sysfs (por defecto, azul del jugador 1)
#
# Uso:
#   ds4-lightbar.py                      # reafirma el color guardado (o sysfs)
#   ds4-lightbar.py --tries 3            # reintenta (util justo al conectar)
#   ds4-lightbar.py --rgb 0,0,64 --save  # elige y recuerda un color
#   ds4-lightbar.py --verbose            # detalle de lo que hace

import argparse
import glob
import os
import struct
import sys
import time
import zlib

# DualShock 4 / DualShock 4 v2 (tambien clones que se identifican igual).
VENDOR_PRODUCT = "054C:09CC"

REPORT_ID_BT = 0x11
REPORT_SIZE_BT = 78
HWCTL_HID = 0x80
HWCTL_CRC32 = 0x40
VALID_FLAG0_MOTOR = 0x01
VALID_FLAG0_LED = 0x02
CRC32_SEED = 0xA2

CONF_PATH = os.path.join(
    os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"),
    "quickshell",
    "lightbar-color.conf",
)


def log(verbose, msg):
    if verbose:
        print(msg, flush=True)


def read_int(path, default=0):
    try:
        with open(path) as f:
            return int(f.read().strip())
    except (OSError, ValueError):
        return default


def parse_rgb(text):
    try:
        parts = [int(v) for v in text.strip().split(",")]
    except ValueError:
        return None
    if len(parts) != 3:
        return None
    return tuple(max(0, min(255, v)) for v in parts)


def load_saved():
    try:
        with open(CONF_PATH) as f:
            return parse_rgb(f.read())
    except OSError:
        return None


def save(rgb):
    try:
        os.makedirs(os.path.dirname(CONF_PATH), exist_ok=True)
        with open(CONF_PATH, "w") as f:
            f.write("%d,%d,%d\n" % rgb)
        return True
    except OSError as e:
        print(f"ds4-lightbar: no pude guardar {CONF_PATH}: {e}", file=sys.stderr)
        return False


def find_lightbars():
    """Devuelve [(prefijo, base_leds, hiddev)] para cada DS4 conectado."""
    found = []
    for red in glob.glob("/sys/class/leds/*:red"):
        real = os.path.realpath(red)
        if VENDOR_PRODUCT.upper() not in real.upper():
            continue
        base = os.path.dirname(real)
        hiddev = os.path.dirname(base)
        prefix = os.path.basename(real)[: -len(":red")]
        found.append((prefix, base, hiddev))
    return found


def led_path(base, prefix, color):
    return os.path.join(base, f"{prefix}:{color}", "brightness")


def sysfs_read(base, prefix):
    enabled = read_int(led_path(base, prefix, "global"), 1)
    if not enabled:
        return (0, 0, 0)
    return (read_int(led_path(base, prefix, "red")),
            read_int(led_path(base, prefix, "green")),
            read_int(led_path(base, prefix, "blue")))


def sysfs_write(base, prefix, rgb):
    """Deja el color en el kernel. False si no hay permiso (sin regla udev)."""
    red, green, blue = led_path(base, prefix, "red"), \
        led_path(base, prefix, "green"), led_path(base, prefix, "blue")
    if not os.access(red, os.W_OK):
        return False
    try:
        # Colores primero y global despues: el ultimo write es el que genera
        # el reporte final, y asi ya lleva el color nuevo.
        for path, value in ((red, rgb[0]), (green, rgb[1]), (blue, rgb[2])):
            with open(path, "w") as f:
                f.write(str(value))
        with open(led_path(base, prefix, "global"), "w") as f:
            f.write("0" if rgb == (0, 0, 0) else "1")
        return True
    except OSError as e:
        print(f"ds4-lightbar: sysfs: {e}", file=sys.stderr)
        return False


def hidraw_node(hiddev):
    """Solo Bluetooth (uhid): en USB el kernel manda el color sin ayuda."""
    if "/uhid/" not in hiddev:
        return None
    for entry in glob.glob(os.path.join(hiddev, "hidraw", "hidraw*")):
        node = "/dev/" + os.path.basename(entry)
        if os.path.exists(node) and os.access(node, os.W_OK):
            return node
    return None


def build_report(red, green, blue):
    buf = bytearray(REPORT_SIZE_BT)
    buf[0] = REPORT_ID_BT
    buf[1] = HWCTL_HID | HWCTL_CRC32
    buf[2] = 0x00  # audio_control: sin audio
    # Igual que el kernel: manda motor y lightbar juntos porque algunos
    # mandos de terceros cancelan uno si el otro no viene en el mismo reporte.
    buf[3] = VALID_FLAG0_MOTOR | VALID_FLAG0_LED
    buf[4] = 0x00
    buf[8] = red & 0xFF
    buf[9] = green & 0xFF
    buf[10] = blue & 0xFF
    crc = zlib.crc32(bytes([CRC32_SEED]) + bytes(buf[: REPORT_SIZE_BT - 4]))
    buf[REPORT_SIZE_BT - 4:] = struct.pack("<I", crc & 0xFFFFFFFF)
    return bytes(buf)


def send(node, report, tries, delay):
    last_error = None
    for attempt in range(1, tries + 1):
        try:
            with open(node, "wb") as f:
                f.write(report)
            return True
        except OSError as e:
            last_error = e
            if attempt < tries:
                time.sleep(delay)
    if last_error:
        print(f"ds4-lightbar: no pude escribir en {node}: {last_error}", file=sys.stderr)
    return False


def main():
    ap = argparse.ArgumentParser(add_help=True)
    ap.add_argument("--tries", type=int, default=1, help="intentos por mando (default 1)")
    ap.add_argument("--delay", type=float, default=0.35, help="segundos entre intentos")
    ap.add_argument("--rgb", help="fuerza el color, formato R,G,B (0-255)")
    ap.add_argument("--save", action="store_true", help="guarda el color para futuras conexiones")
    ap.add_argument("--verbose", action="store_true")
    args = ap.parse_args()

    forced = None
    if args.rgb:
        forced = parse_rgb(args.rgb)
        if forced is None:
            print("ds4-lightbar: --rgb espera R,G,B (ej: 0,0,64)", file=sys.stderr)
            return 2

    saved = load_saved()
    lightbars = find_lightbars()
    if not lightbars:
        log(args.verbose, "ds4-lightbar: no hay DualShock 4 conectado")
        # Aun asi se puede guardar el color elegido para la proxima conexion.
        if args.save and forced is not None:
            return 0 if save(forced) else 1
        return 0

    # El color guardado manda salvo que se pase --rgb.
    color = forced if forced is not None else saved
    if args.save:
        target = color if color is not None else sysfs_read(*lightbars[0][:2])
        save(target)

    ok = True
    for prefix, base, hiddev in lightbars:
        rgb = color if color is not None else sysfs_read(base, prefix)
        wrote = sysfs_write(base, prefix, rgb)
        log(args.verbose, f"{prefix}: rgb={rgb} sysfs={'ok' if wrote else 'sin permiso'}")
        if not wrote:
            log(args.verbose, "  (instala scripts/99-playstation-leds.rules para que el rumble no lo pise)")

        node = hidraw_node(hiddev)
        if node is None:
            # USB: el kernel ya aplica el color, no hace falta el reporte.
            continue
        if send(node, build_report(*rgb), max(1, args.tries), args.delay):
            log(args.verbose, f"  reporte enviado por {node}")
        else:
            ok = False

    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
