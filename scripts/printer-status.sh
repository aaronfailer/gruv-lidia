#!/usr/bin/env bash
# CUPS "enabled" indica que la cola esta activa, no que el dispositivo este
# conectado. Para impresoras locales comparamos la URI de `lpstat -v` con los
# dispositivos que `lpinfo -v` descubre realmente. Si no hay dispositivo, la
# impresora esta desconectada aunque la cola siga habilitada.
export LC_ALL=C

count=0
while read -r _ name rest; do
    [ -z "$name" ] && continue
    case "$rest" in *" enabled "*) ;; *) continue ;; esac
    case "$name" in *fax*|*Fax*) continue ;; esac

    uri=$(lpstat -v 2>/dev/null | while IFS= read -r line; do
        case "$line" in
            "device for $name: "*) printf '%s' "${line#device for $name: }"; break ;;
        esac
    done)

    if [ -z "$uri" ]; then
        # Cola sin dispositivo declarado: no podemos sondear, se cuenta igual.
        count=$((count + 1))
        continue
    fi

    case "$uri" in
        hp:/usb/*|usb://*|parallel:/dev/*|serial:/dev/*|file:/dev/*|hpfax:/usb/*)
            lpinfo -v 2>/dev/null | grep -Fq "$uri" && count=$((count + 1))
            ;;
        *)
            # Red/IPP: lpinfo no lista dispositivos de red de forma fiable.
            count=$((count + 1))
            ;;
    esac
done < <(lpstat -p 2>/dev/null)

# Con argumento escribe el archivo que lee el FileView del widget; sin el,
# imprime por stdout (util para probar el script a mano).
echo "$count" > "${1:-/dev/stdout}"
