#!/bin/bash
# Carril lento: metadatos caros via D-Bus. Corre cada 60s, NO cada tick.
#
# Por que tan espaciado: pedir 12 propiedades sobre 44 unidades por D-Bus cuesta
# ~117ms medidos. El carril rapido (qs-resources-fast.sh) saca RAM, CPU y PIDs
# leyendo los cgroups en ~0.9ms. Acui solo falta lo que no cambia: descripcion,
# ruta del unit file, ExecStart, estado. Eso se cachea y se refresca una vez por
# minuto sin que se note.
#
# Emite el estado de los servicios en ejecucion, ambos scopes, en TSV.
# Formato:
#   ###SYS | ###USR
#   nombre  descripcion  active  sub  unitFileState  mainPid  fragmentPath  execPath  controlGroup
#
# systemctl se invoca UNA vez por scope: la salida se guarda en variable y
# de ahi se derivan las filas.

render() {
    # $1 = scope ("system" | "user"). Sin esto se leeria la unidad del scope
    # equivocado y aparecerian datos de otro servicio con el mismo nombre.
    # Hay nombres que existen en los dos scopes: dbus-broker.service.
    local -a sc=()
    if [ "$1" = "user" ]; then sc=(--user); fi
    shift
    systemctl "${sc[@]}" show --no-pager \
        -p Id -p Description -p ActiveState -p SubState \
        -p UnitFileState -p MainPID -p FragmentPath -p ExecStart \
        -p ControlGroup \
        "$@" 2>/dev/null |
    awk '
    function flush() {
        if (id == "") return
        gsub(/\t/, " ", desc)
        gsub(/\n/, " ", desc)
        print id "\t" desc "\t" active "\t" substate "\t" ufs "\t" pid "\t" frag "\t" exec "\t" cg
        id=""; desc=""; active=""; substate=""; ufs=""; pid=""; frag=""; exec=""; cg=""
    }
    /^Id=/        { flush(); id = substr($0, 4) }
    /^Description=/ { desc = substr($0, 13) }
    /^ActiveState=/ { active = substr($0, 13) }
    /^SubState=/  { substate = substr($0, 10) }
    /^UnitFileState=/ { ufs = substr($0, 15) }
    /^MainPID=/   { pid = substr($0, 9) }
    /^FragmentPath=/ { frag = substr($0, 14) }
    /^ExecStart=/ { if (match($0, /path=[^ ;}]+/)) exec = substr($0, RSTART+5, RLENGTH-5) }
    /^ControlGroup=/ { cg = substr($0, 14) }
    END { flush() }
    '
}

collect() {
    local scope="$1"; shift
    local sysflag=()
    if [ "$scope" = "user" ]; then sysflag=(--user); fi
    local -a units=()
    mapfile -t units < <(systemctl "${sysflag[@]}" list-units --type=service --state=running \
        --no-legend --no-pager 2>/dev/null | awk '{ print $1 }')
    [ ${#units[@]} -eq 0 ] && return 0
    render "$scope" "${units[@]}"
}

SYS_OUT=$(collect system)
USR_OUT=$(collect user)

echo "###SYS"
[ -n "$SYS_OUT" ] && printf '%s\n' "$SYS_OUT"
echo "###USR"
[ -n "$USR_OUT" ] && printf '%s\n' "$USR_OUT"

# ---- Procesos que NO pertenecen a ninguna unidad systemd --------------------
# Hace falta mostrarlos porque en la practica son los que mas RAM consumen: en
# esta maquina opencode, opera y el propio panel suman mas que los 43 servicios
# juntos. Sin esto, el ranking de RAM de servicios daria tailscaled con 78 MB
# como "el que mas RAM usa" mientras opera se come 1.5 GB, y el numero seria
# cierto pero la conclusion que induciría, falsa.
#
# Se filtran con cgroup.procs: todo PID que pertenece a alguna unidad running
# queda fuera, y lo que sobra es "suelto".
mapfile -t CGS < <(printf '%s\n%s\n' "$SYS_OUT" "$USR_OUT" |
                 awk -F'\t' 'NF>=9 && $9 != "" { print $9 }' | sort -u)

declare -A OWNED=()
for cg in "${CGS[@]}"; do
    [ -r "/sys/fs/cgroup$cg/cgroup.procs" ] || continue
    p=$(< "/sys/fs/cgroup$cg/cgroup.procs")
    for pid in ${p//$'\n'/ }; do
        OWNED[$pid]=1
    done
done

echo "###LOOSE"
# Se toman los 40 mas gordos y de ahi se descartan los que pertenecen a alguna
# unidad. El filtro va en bash porque OWNED es un array de bash: awk no lo ve.
ps -eo pid=,rss=,comm= --sort=-rss 2>/dev/null | head -40 | \
while read -r pid rss comm; do
    [ -n "${OWNED[$pid]:-}" ] && continue
    printf '%s\t%s\t%s\n' "$pid" "$rss" "$comm"
done | head -5

exit 0
