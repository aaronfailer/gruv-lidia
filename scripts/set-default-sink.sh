#!/usr/bin/env bash
# Elige la salida de audio por defecto y se lleva el audio que ya está sonando.
#
# Uso: set-default-sink.sh <id>
#
# El widget de volumen muestra los ids de `wpctl status`. Cambiar el default con
# `wpctl set-default` no mueve los streams ya conectados, así que además los
# pasamos al sink elegido con `pactl move-sink-input`. Así, al elegir la Scarlett
# mientras suena algo en el mando, el audio se va con el cambio y el mando queda
# en silencio.
set -u

id=${1:-}
if [ -z "$id" ]; then
    echo "uso: set-default-sink.sh <id>" >&2
    exit 2
fi

# El id de `wpctl status` es el del nodo de PipeWire; el nombre es lo que usa
# pactl para mover los streams.
sink=$(wpctl inspect "$id" 2>/dev/null \
    | sed -n 's/.*node\.name = "\(.*\)"/\1/p' | head -n 1)
if [ -z "$sink" ]; then
    echo "no encuentro un sink con id $id" >&2
    exit 1
fi

if ! wpctl set-default "$id"; then
    echo "no se pudo cambiar la salida por defecto a $id" >&2
    exit 1
fi

# Mover todos los streams actuales; si uno falla (por ejemplo, se cerró en el
# medio) seguimos con el resto.
pactl list short sink-inputs 2>/dev/null | cut -f1 | while read -r input; do
    [ -n "$input" ] || continue
    pactl move-sink-input "$input" "$sink" >/dev/null 2>&1 || true
done
