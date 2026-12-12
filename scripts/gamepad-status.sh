#!/bin/sh
# Estado de los gamepads PlayStation conectados a la PC.
#
# Salida key=value (la parsea GamepadStore.qml):
#   PHYS=0|1         DualShock 4 fisico por USB/Bluetooth (:red/:green/:blue)
#   VIRT=0|1         DualSense virtual de Sunshine (uhid, un solo LED RGB)
#   VIRT_CAP=...     capacidad 0..100 que publica el kernel para el virtual
#   VIRT_STATUS=...  Charging | Discharging | Full | Not charging
#   VIRT_LED=r,g,b   color actual del LED RGB del mando virtual
#
# El mando virtual lo crea Sunshine al abrir la sesion (libvirtualhid), asi que
# no esta en Quickshell.Bluetooth: se detecta por la ruta sysfs del
# power_supply, que cuelga de /devices/virtual/misc/uhid/.
#
# La bateria del virtual es full/100% mientras el cliente no mande eventos
# (libvirtualhid escribe ese valor por defecto). GamepadStore lo trata como
# "sin dato" hasta que el numero cambie.

phys=0
virt=0
cap=""
status=""
led=""

for red in /sys/class/leds/*:red; do
    [ -e "$red" ] || continue
    case "$(readlink -f "$red" 2>/dev/null)" in
        *054C:09CC*|*054c:09cc*) phys=1 ;;
    esac
done

for supply in /sys/class/power_supply/ps-controller-battery-*; do
    [ -e "$supply" ] || continue
    case "$(readlink -f "$supply" 2>/dev/null)" in
        */virtual/misc/uhid/*) ;;
        *) continue ;;
    esac
    virt=1
    cap=$(cat "$supply/capacity" 2>/dev/null)
    status=$(cat "$supply/status" 2>/dev/null)
done

if [ "$virt" = 1 ]; then
    for node in /sys/class/leds/*:rgb:indicator; do
        [ -e "$node" ] || continue
        case "$(readlink -f "$node" 2>/dev/null)" in
            *054C:0CE6*|*054c:0ce6*)
                led=$(tr ' ' ',' < "$node/multi_intensity" 2>/dev/null)
                ;;
        esac
    done
fi

echo "PHYS=$phys"
echo "VIRT=$virt"
echo "VIRT_CAP=$cap"
echo "VIRT_STATUS=$status"
echo "VIRT_LED=$led"
