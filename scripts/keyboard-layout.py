#!/usr/bin/env python3
"""Extrae el layout de teclado activo de Hyprland y lo entrega como JSON.

El teclado en pantalla no adivina el layout: lee el mismo layout que usa el
compositor (hyprctl devices) y saca las leyendas reales con libxkbcommon. Asi
la Ñ aparece en su tecla en es, y cualquier otro layout conserva sus teclas.

Salida (stdout, una sola linea JSON):

    {
      "layout": "es",
      "layoutName": "Spanish",
      "keys": {
        "39": {
          "labels": ["ñ", "Ñ", "", ""],      # nivel 0..3 ya listo para mostrar
          "deads":  ["", "", "dead_tilde", ""],
          "sym": "ntilde"                    # keysym de nivel 0 para atajos
        }, ...
      },
      "compose": {"dead_acute|a": "á", ...},
      "deadText": {"dead_acute": "´", ...}
    }

No usa XKB_KEY_* de Python: libxkbcommon entrega los nombres y los simbolos
Unicode directamente, que es lo que necesitamos para wtype.
"""

import ctypes
import json
import os
import subprocess
import sys
import unicodedata

# Nombres de keysym muerto -> caracter espaciado que se inyecta si no compone.
DEAD_TEXT = {
    "dead_grave": "`",
    "dead_acute": "´",
    "dead_circumflex": "^",
    "dead_tilde": "~",
    "dead_diaeresis": "¨",
    "dead_cedilla": "¸",
    "dead_caron": "ˇ",
    "dead_breve": "˘",
    "dead_macron": "¯",
    "dead_abovering": "˚",
    "dead_doubleacute": "˝",
    "dead_belowdot": ".",
    "dead_abovedot": "˙",
    "dead_hook": "̉",
    "dead_horn": "̛",
    "dead_ogonek": "˛",
    "dead_stroke": "/",
    "dead_currency": "¤",
    "dead_greek": "µ",
    "dead_voiced_sound": "゛",
    "dead_semivoiced_sound": "゜",
}

# Marca combinante Unicode de cada dead key. Se usa para generar composiciones
# con NFC: dead_acute + a -> a + U+0301 -> á.
DEAD_COMBINING = {
    "dead_grave": "\u0300",
    "dead_acute": "\u0301",
    "dead_circumflex": "\u0302",
    "dead_tilde": "\u0303",
    "dead_macron": "\u0304",
    "dead_breve": "\u0306",
    "dead_abovedot": "\u0307",
    "dead_diaeresis": "\u0308",
    "dead_hook": "\u0309",
    "dead_abovering": "\u030A",
    "dead_doubleacute": "\u030B",
    "dead_caron": "\u030C",
    "dead_cedilla": "\u0327",
    "dead_ogonek": "\u0328",
    "dead_belowdot": "\u0323",
    "dead_horn": "\u031B",
}


class RuleNames(ctypes.Structure):
    _fields_ = [
        ("rules", ctypes.c_char_p),
        ("model", ctypes.c_char_p),
        ("layout", ctypes.c_char_p),
        ("variant", ctypes.c_char_p),
        ("options", ctypes.c_char_p),
    ]


def load_xkbcommon():
    for name in ("libxkbcommon.so.0", "libxkbcommon.so"):
        try:
            return ctypes.CDLL(name)
        except OSError:
            continue
    raise RuntimeError("libxkbcommon no esta disponible")


def pick_layout():
    """Devuelve (layout, variant, options, nombre visible) del teclado activo."""
    try:
        raw = subprocess.check_output(
            ["hyprctl", "-j", "devices"], text=True, timeout=2
        )
        devices = json.loads(raw)
    except Exception:
        devices = {}

    keyboards = devices.get("keyboards") or []
    chosen = None
    for kb in keyboards:
        if kb.get("main") and kb.get("layout"):
            chosen = kb
            break
    if chosen is None:
        for kb in keyboards:
            if kb.get("layout"):
                chosen = kb
                break
    if chosen is None:
        chosen = {}

    layouts = [x for x in str(chosen.get("layout", "")).split(",") if x]
    variants = str(chosen.get("variant", "")).split(",")
    try:
        index = int(chosen.get("active_layout_index", 0) or 0)
    except (TypeError, ValueError):
        index = 0

    layout = layouts[index] if 0 <= index < len(layouts) else (layouts[0] if layouts else "us")
    variant = variants[index] if 0 <= index < len(variants) else (variants[0] if variants else "")

    return {
        "layout": layout or "us",
        "variant": variant or "",
        "options": str(chosen.get("options", "") or ""),
        "layoutName": str(chosen.get("active_keymap", "") or layout or "us"),
    }


def make_keymap(lib, info):
    ctx = lib.xkb_context_new(0)
    if not ctx:
        raise RuntimeError("xkb_context_new fallo")
    names = RuleNames(
        b"evdev",
        None,
        info["layout"].encode(),
        info["variant"].encode() if info["variant"] else None,
        info["options"].encode() if info["options"] else None,
    )
    keymap = lib.xkb_keymap_new_from_names(ctx, ctypes.byref(names), 0)
    if not keymap:
        # Algunos layouts no aceptan las options de Hyprland; reintentamos sin
        # ellas antes de caer a us.
        names.options = None
        keymap = lib.xkb_keymap_new_from_names(ctx, ctypes.byref(names), 0)
    if not keymap:
        names.layout = b"us"
        names.variant = None
        keymap = lib.xkb_keymap_new_from_names(ctx, ctypes.byref(names), 0)
    if not keymap:
        raise RuntimeError("xkb_keymap_new_from_names fallo")
    return keymap


def keysym_text(lib, sym):
    buf = ctypes.create_string_buffer(32)
    n = lib.xkb_keysym_to_utf8(sym, buf, 32)
    if n <= 0:
        return ""
    return buf.value.decode("utf-8", "replace")


def keysym_name(lib, sym):
    buf = ctypes.create_string_buffer(64)
    lib.xkb_keysym_get_name(sym, buf, 64)
    return buf.value.decode("utf-8", "replace")


def level_syms(lib, keymap, evdev, level):
    out = ctypes.POINTER(ctypes.c_uint32)()
    n = lib.xkb_keymap_key_get_syms_by_level(
        keymap, evdev + 8, 0, level, ctypes.byref(out)
    )
    return [out[i] for i in range(n)] if n > 0 else []


def display_label(lib, text, dead, level):
    if dead:
        return DEAD_TEXT.get(dead, "◌")
    if text:
        return text
    return ""


def main():
    info = pick_layout()
    lib = load_xkbcommon()

    # Firmas de libxkbcommon.
    lib.xkb_context_new.restype = ctypes.c_void_p
    lib.xkb_context_new.argtypes = [ctypes.c_int]
    lib.xkb_keymap_new_from_names.restype = ctypes.c_void_p
    lib.xkb_keymap_new_from_names.argtypes = [
        ctypes.c_void_p,
        ctypes.POINTER(RuleNames),
        ctypes.c_int,
    ]
    lib.xkb_keymap_key_get_syms_by_level.restype = ctypes.c_int
    lib.xkb_keymap_key_get_syms_by_level.argtypes = [
        ctypes.c_void_p,
        ctypes.c_uint32,
        ctypes.c_uint32,
        ctypes.c_uint32,
        ctypes.POINTER(ctypes.POINTER(ctypes.c_uint32)),
    ]
    lib.xkb_keysym_to_utf8.restype = ctypes.c_int
    lib.xkb_keysym_to_utf8.argtypes = [ctypes.c_uint32, ctypes.c_char_p, ctypes.c_size_t]
    lib.xkb_keysym_get_name.restype = ctypes.c_int
    lib.xkb_keysym_get_name.argtypes = [ctypes.c_uint32, ctypes.c_char_p, ctypes.c_size_t]

    keymap = make_keymap(lib, info)

    keys = {}
    chars = set()
    dead_names = set()

    # Teclas fisicas que puede usar el widget (evdev, sin el offset +8).
    for evdev in range(1, 128):
        labels = []
        deads = []
        for level in range(4):
            syms = level_syms(lib, keymap, evdev, level)
            text = ""
            dead = ""
            if syms:
                text = keysym_text(lib, syms[0])
                name = keysym_name(lib, syms[0])
                if name.startswith("dead_"):
                    dead = name
                    dead_names.add(name)
            labels.append(display_label(lib, text, dead, level))
            deads.append(dead)
            for ch in text:
                if ch.strip():
                    chars.add(ch)

        syms0 = level_syms(lib, keymap, evdev, 0)
        sym0 = keysym_name(lib, syms0[0]) if syms0 else ""
        if not any(labels) and not any(deads):
            continue
        keys[str(evdev)] = {"labels": labels, "deads": deads, "sym": sym0}

    # Composiciones: dead + caracter base -> caracter NFC de un solo code point.
    compose = {}
    for dead in sorted(dead_names):
        combining = DEAD_COMBINING.get(dead)
        if not combining:
            continue
        for base in sorted(chars):
            composed = unicodedata.normalize("NFC", base + combining)
            if len(composed) == 1 and composed != base:
                compose[f"{dead}|{base}"] = composed

    dead_text = {name: DEAD_TEXT.get(name, "") for name in sorted(dead_names)}

    print(
        json.dumps(
            {
                "layout": info["layout"],
                "layoutName": info["layoutName"],
                "keys": keys,
                "compose": compose,
                "deadText": dead_text,
            },
            ensure_ascii=False,
            separators=(",", ":"),
        )
    )


if __name__ == "__main__":
    try:
        main()
    except Exception as exc:  # noqa: BLE001 - el widget debe poder caer a us
        print(json.dumps({"error": str(exc)}), file=sys.stderr)
        sys.exit(1)
