#!/bin/bash
# Carril de red: bytes de red por unidad via IPAccounting.
#
# Por que systemctl y no cgroups: en cgroup v2 no hay controlador net, asi que
# no existe net/dev por unidad. IPAccounting lo resuelve el kernel y systemd lo
# expone como IPIngressBytes / IPEgressBytes.
#
# Por que SOLO unidades de sistema: medido en esta maquina, el contador se
# adjunta en el ambito de sistema y no en el de usuario. Prueba controlada con
# 1 MB por /dev/tcp en los dos ambitos, con el receptor confirmando 1048576
# bytes en ambos casos:
#     unidad de sistema -> egress 1053472   ingress 4480
#     unidad de usuario -> [no data]        [no data]
# Montar bpffs no lo cambia. Es un limite de permisos del gestor de usuario
# para adjuntar el programa BPF, no una opcion de configuracion faltante. Por
# eso las unidades de usuario salen con -1 y el panel las muestra como "-".
#
# Entrada: pares  <scope>:<nombre>  por argv (los de scope "u" se descartan).
# Salida:   ###NET <epoch_microsegundos>
#           <scope>:<nombre> <TAB> ingressBytes <TAB> egressBytes
#           ###ND <clave>   (si el contador no esta disponible)
#
# Los valores son ACUMULADOS desde el arranque, no tasas: la tasa la calcula QML
# con la diferencia entre muestras, igual que CPU y disco. Un solo systemctl
# show con todas las unidades: pedirlo de a unoseria 25 idas a D-Bus.

LC_ALL=C

printf '###NET\t%s\n' "${EPOCHREALTIME/./}"

# Se descartan las de usuario: preguntar por ellas gasta D-Bus y siempre
# contesta [no data].
#
# OJO: a systemctl hay que pasarle el NOMBRE de la unidad pelado, no la clave
# "s:nombre.service" que usa el store. systemctl no reconoce el prefijo, lo
# devuelve tal cual en Id y omite los contadores, asi que todas las unidades
# caen en "sin dato" sin que se note por que.
args=()
for pair in "$@"; do
    [ "${pair#u:}" != "$pair" ] && continue
    args+=("${pair#s:}")
done
[ ${#args[@]} -eq 0 ] && exit 0

out=$(systemctl show --no-pager \
        -p Id -p IPIngressBytes -p IPEgressBytes \
        "${args[@]}" 2>/dev/null) || exit 0

# systemctl show responde en bloques de propiedades por unidad:
#   Id=foo.service
#   IPIngressBytes=123
#   IPEgressBytes=456
#   Id=bar.service
#   ...
# Los valores se sacan con sub(/^[^=]*=/) y NO con substr($0, N): los prefijos
# tienen largo distinto (Id= son 3, IPIngressBytes= son 15, IPEgressBytes= son
# 14) y un offset mal se come el primer digito. Con un valor de un solo digito
# eso deja la cadena vacia y la unidad cae al caso "sin dato"; con varios
# digitos devuelve un numero plausible pero falso, que es peor.
printf '%s\n' "$out" | awk '
    function flush() {
        if (id == "") return
        if (ing ~ /^[0-9]+$/ && eg ~ /^[0-9]+$/) {
            print "s:" id "\t" ing "\t" eg
        } else {
            print "###ND\ts:" id
        }
        id=""; ing=""; eg=""
    }
    /^Id=/             { flush(); id = $0; sub(/^Id=/, "", id) }
    /^IPIngressBytes=/ { ing = $0; sub(/^IPIngressBytes=/, "", ing) }
    /^IPEgressBytes=/  { eg  = $0; sub(/^IPEgressBytes=/,  "", eg) }
    END { flush() }
'

exit 0
