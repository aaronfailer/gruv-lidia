#!/bin/bash
# Carril GPU: bajo demanda, no es un daemon. ~59ms por llamada (dos procesos).
#
# Son DOS fuentes porque este driver no las unifica: --query-accounted-apps, que
# seria la unica que daria porcentaje y MiB juntos, no existe aca.
#   pmon               -> sm% (shader), men% (ancho de banda), enc% (NVENC)
#   --query-compute-apps -> MiB de VRAM por PID
#
# Ojo con el nombre de las columnas: la 'mem' de pmon NO es la memoria ocupada,
# es el porcentaje de ancho de banda de memoria. El espacio ocupado sale de la
# otra llamada. Confundir las dos seria mostrar "3%" cuando el proceso tiene
# 198 MiB dessus.
#
# Salida:  ###GPU <epoch_microsegundos>
#          pid <TAB> sm <TAB> bandwidth <TAB> enc <TAB> vramMiB
# Con -1 donde el dato no existe, y 0 donde pmon|reporta '-' (sin actividad).

LC_ALL=C

printf '###GPU\t%s\n' "${EPOCHREALTIME/./}"

declare -A vram
while IFS=, read -r pid mem; do
    pid=${pid// /}
    mem=${mem// /}
    [ -n "$pid" ] || continue
    [ -n "$mem" ] || mem=-1
    vram[$pid]=$mem
done < <(nvidia-smi --query-compute-apps=pid,used_gpu_memory \
             --format=csv,noheader,nounits 2>/dev/null)

# pmon promedia durante 1s: su ventana es mas ancha que la de nuestro carril de
# 1s, asi que enc y sm llegan con 1s de retraso respecto a RAM y CPU.
# Process substitution en vez de pipe, para que vram sobreviva en este shell.
while read -r gpu pid type sm bandwidth enc rest; do
    case "$gpu" in
        ''|'#') continue;;                  # lineas de encabezado
    esac
    pid=${pid// /}
    [ -n "$pid" ] || continue
    printf '%s\t%s\t%s\t%s\t%s\n' \
        "$pid" "${sm/-/0}" "${bandwidth/-/0}" "${enc/-/0}" "${vram[$pid]:--1}"
done < <(nvidia-smi pmon -c 1 2>/dev/null)

exit 0
