#!/bin/bash
# Carril rapido: lee los cgroups directamente del filesystem.
#
# Por que no systemctl: pedir 12 propiedades por D-Bus sobre 44 unidades cuesta
# ~117ms medidos. Leer memory.current, cpu.stat y cgroup.procs cuesta ~3ms por
# la misma informacion, sin D-Bus y sin permisos especiales (los tres archivos
# son -r--r--r--). Por eso esto corre cada 1s y systemctl cada 60s.
#
# Entrada: pares  <scope>:<nombre>=<controlGroup>  por argv, donde <scope> es
#         "s" o "u". El scope va en la clave porque hay nombres repetidos entre
#         scopes: dbus-broker.service corre como servicio de SISTEMA y como
#         servicio de USUARIO, con la misma clave si solo se usa el nombre.
# Salida:   ###FAST <epoch_microsegundos>
#           <scope>:<nombre> <TAB> ramBytes <TAB> cpuNanos <TAB> pid,pid,pid <TAB> diskBytes
#         ###DUP <clave>   (si dos unidades coinciden en la misma clave)
#
# Un valor ausente se emite como -1, no como 0: "no se pudo leer" y "no usa
# recursos" son cosas distintas y el ranking las tiene que separar.
#
# diskBytes es un acumulado desde el arranque, NO una tasa: la tasa la calcula
# QML con la diferencia entre muestras, igual que la CPU. Viene de
# /proc/<pid>/io, no del io.stat del cgroup, porque en este arbol de cgroup v2
# el controlador io no esta habilitado en subtree_control y por eso ninguna
# unidad tiene io.stat. Medido: los 67 pids de las 44 unidades se leen en ~1ms.

LC_ALL=C          # sin esto EPOCHREALTIME sale con coma decimal y rompe la tasa
ROOT=/sys/fs/cgroup

printf '###FAST\t%s\n' "${EPOCHREALTIME/./}"

declare -A seen
dups=""

for pair in "$@"; do
    key=${pair%%:*}                        # s | u
    rest=${pair#*:}
    name=${rest%%=*}
    cg=${rest#*=}
    [ "$key" = "$pair" ] && continue        # sin ':': entrada invalida
    [ "$name" = "$rest" ] && continue       # sin '=': entrada invalida

    # Un guion bajo en el nombre de la variable es un nombre de variable valido,
    # pero bash lo reinicia solo despues de cada comando. Por eso el campo de
    # uso de CPU se llama "use" y no "_".
    # La deduplicacion va sobre scope:nombre, no sobre el scope solo: si se
    # comparara solo el scope, las 25 unidades de sistema colgarían en la misma
    # clave "s" y todas aparecerian como duplicadas.
    if [ -n "${seen[$key:$name]:-}" ]; then
        dups="$dups$key:$name "
    else
        seen[$key:$name]=1
    fi
    dir="$ROOT$cg"

    ram=-1
    if [ -r "$dir/memory.current" ]; then
        IFS= read -r ram < "$dir/memory.current"
        [ -n "$ram" ] || ram=-1
    fi

    cpu=-1
    if [ -r "$dir/cpu.stat" ]; then
        # La primera linea de cpu.stat es siempre usage_usec, y el archivo
        # arranca con numeros (no con 'max'), asi que este read no falla.
        # OJO: aqui NO se pone IFS=. Con IFS vacio read no hace word splitting
        # y toda la linea cae en $key dejando $use vacio.
        read -r ckey use < "$dir/cpu.stat"
        if [ -n "$use" ]; then
            cpu=$((use * 1000))             # de microsegundos a nanosegundos
        fi
    fi

    # $(<archivo) es una redireccion de bash: lee sin forkear cat. Con $(cat)
    # serian 86 forks solo en este paso.
    pids=
    if [ -r "$dir/cgroup.procs" ]; then
        pids=$(< "$dir/cgroup.procs")
        pids=${pids//$'\n'/,}
        pids=${pids%,}
    fi

    # I/O de disco real (lo que fue al bloque, no lo que se lee de cache), por
    # pid. Los pids mueren entre el cgroup.procs de arriba y esta lectura, asi
    # que el -r es obligatorio: sin el, bash escupe errores a stderr y el campo
    # sale vacio.
    #
    # OJO con el formato: /proc/<pid>/io es "clave: valor", una por linea, NO
    # separado por espacios. Un `read -r _ _ _ _ rb wb _` solo lee la primera
    # linea (rchar) y deja rb/wb vacios, y el total salia 0 siempre. Se parsea
    # por nombre con expansiones de parametro, que son bash puro: con awk o
    # grep seria un fork por pid (86 por pasada).
    disk=-1
    if [ -n "$pids" ]; then
        disk=0
        IFS=',' read -r -a plist <<< "$pids"
        for pid in "${plist[@]}"; do
            [ -r "/proc/$pid/io" ] || continue
            io=$(< "/proc/$pid/io")
            rb=${io#*read_bytes:}; rb=${rb%%$'\n'*}; rb=${rb// /}
            wb=${io#*write_bytes:}; wb=${wb%%$'\n'*}; wb=${wb// /}
            case $rb$wb in
                ''|*[!0-9]*) continue ;;      # vacio o no numerico: no suma
            esac
            disk=$((disk + rb + wb))
        done
    fi

    printf '%s:%s\t%s\t%s\t%s\t%s\n' "$key" "$name" "$ram" "$cpu" "$pids" "$disk"
done

if [ -n "$dups" ]; then
    printf '###DUP\t%s\n' "$dups"
fi

exit 0
