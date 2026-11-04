#!/bin/bash
# Controla el block size (quantum) del grafo de PipeWire para todo el sistema.
#
#   lowlatency-quantum.sh get           -> imprime el quantum efectivo
#   lowlatency-quantum.sh set <frames>  -> lo fija en vivo e imprime el valor
#   lowlatency-quantum.sh auto          -> devuelve el control a PipeWire
#
# POR QUE clock.force-quantum Y NO default.clock.quantum-floor/limit
# -------------------------------------------------------------------
# floor y limit se estaban escribiendo a 128 y esa fue la causa real del
# sintoma. Fijando min-quantum = max-quantum = 128 el grafo no puede elegir un
# buffer de verdad: medido sobre la Scarlett Solo, el colchon de datos en cola
# en el anillo ALSA caia a 6 frames (125 us) con un periodo de 64 frames
# (1,33 ms). Un colchon de 125 us se agota con cualquier retraso de
# planificacion, y el dispositivo se alimenta a mordiscos irregulares: eso se
# oye como ondulacion de tono, no como clics. Con un cliente Pulse normal el
# colchon es de 256 frames (5,3 ms), o sea 50 veces mas.
#
# clock.force-quantum fija el mismo quantum nominal (128) pero deja que
# min-quantum y max-quantum sigan libres, asi que PipeWire mantiene un buffer
# real. Medido con force-quantum=128: colchon de 301 frames. La latencia
# nominal es identica; la diferencia es todo el margen de seguridad.
#
# Ademas se aplica en vivo con pw-metadata. La version anterior reescribia el
# archivo de configuracion y reiniciaba pipewire, pipewire-pulse y wireplumber,
# lo que mataba el server JACK y hacia caer REAPER en cada cambio de quantum.
#
# A stdout va solo el numero final (lo lee el widget de la barra); el progreso
# y los errores van a stderr y al status file.

STATUS="/tmp/qs_latency_status.txt"
VALIDES="0 32 64 128 256 512 1024 2048"

export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=$XDG_RUNTIME_DIR/bus}"

# stdout lleva solo el quantum final (lo lee el widget); el resto va al status
# file, que el panel muestra como "aplicando..." o como el error si hubo uno.
estado() { echo "$*" >"$STATUS"; }

# pw-metadata imprime las claves del store "settings" como
#   update: id:0 key:'clock.quantum' value:'128'
leer() {
    pw-metadata -n settings 0 2>/dev/null |
        sed -n "s/.*key:'$1' value:'\([0-9-]*\).*/\1/p" | head -1
}

# El quantum que el grafo esta usando ahora, no el que le pedimos.
efectivo() { leer clock.quantum; }

# Lo que le imponemos nosotros, 0 = PipeWire elige.
forzado() { v=$(leer clock.force-quantum); echo "${v:-?}"; }

# El periodo que el driver negocia con la salida activa, que es lo que de verdad
# fija la latencia y el colchon del anillo. clock.quantum no sirve para esto:
# con REAPER abierto via JACK el grafo se queda clavado en 128 y force-quantum
# actua sobre el periodo.
#
# Rama 1: la Scarlett (card2). Es el caso medido y calibrado, asi que gana
# SIEMPRE que este abierta. La rama 1 es identica a la que habia antes, para no
# cambiar ni un milisegundo del comportamiento que ya funciona con REAPER.
# Rama 2: solo corre con la Scarlett cerrada, para que el panel tambien pueda
# medir por HDMI o por el audio interno en vez de quedarse ciego.
# Si no hay ninguna PCM abierta no hay periodo que leer y se devuelve 1, que es
# el mismo caso que ya cubria el "else" de aplicar().
#
# El glob 'pcm*p' matchea solo playback porque termina en p: las capturas
# pcm*c quedan fuera, igual que antes, que solo miraba pcm0p. El '/sub0' es
# necesario: la ruta real es cardN/pcmNp/sub0/hw_params, sin el cuelga el glob.
#
# Si una PCM esta cerrada, sed no extrae nada y el valor queda vacio. Ese es el
# unico criterio valido para saber si un dispositivo esta abierto: NO sirve
# test -s ni stat, porque /proc/asound/*/hw_params es un archivo pseudo del
# kernel que stat reporta con tamano 0 siempre, incluso con el dispositivo
# abierto. Un guard -s ahi daria falso siempre y dejaria la rama 2 muerta.
#
# El fallback recorre las tarjetas en orden ascendente (card0, card1, card2) y
# se queda con la primera abierta, asi que si la interna y el HDMI estuvieran
# abiertos a la vez mediria la interna. En la practica nunca estan los dos a la
# vez, y la Scarlett ya esta cubierta por la rama 1 con prioridad.
periodo() {
    local p q hw

    p=$(sed -n 's/.*period_size *: *\([0-9]*\).*/\1/p' \
        /proc/asound/card2/pcm0p/sub0/hw_params 2>/dev/null | head -1)
    [ -n "$p" ] && [ "$p" != "0" ] && { echo "$p"; return 0; }

    for hw in /proc/asound/card*/pcm*p/sub0/hw_params; do
        q=$(sed -n 's/.*period_size *: *\([0-9]*\).*/\1/p' "$hw" 2>/dev/null | head -1)
        [ -n "$q" ] && [ "$q" != "0" ] && { echo "$q"; return 0; }
    done
    return 1
}

# El mismo criterio que periodo(), pero del lado del microfono. La Scarlett
# primero (card2/pcm0c) porque ahi esta el micro, y si esta cerrada cualquier
# otra capture abierta. El glob 'pcm*c' matchea solo captura por la c final.
# Cuando REAPER tiene el micro cerrado, sed no extrae nada y se devuelve 1, que
# es el caso normal si no se esta grabando.
periodo_entrada() {
    local q hw

    q=$(sed -n 's/.*period_size *: *\([0-9]*\).*/\1/p' \
        /proc/asound/card2/pcm0c/sub0/hw_params 2>/dev/null | head -1)
    [ -n "$q" ] && [ "$q" != "0" ] && { echo "$q"; return 0; }

    for hw in /proc/asound/card*/pcm*c/sub0/hw_params; do
        q=$(sed -n 's/.*period_size *: *\([0-9]*\).*/\1/p' "$hw" 2>/dev/null | head -1)
        [ -n "$q" ] && [ "$q" != "0" ] && { echo "$q"; return 0; }
    done
    return 1
}

# El colchon del anillo, en tiempo real. Esto es lo que separa "128 te da
# 1,33 ms" de "128 te da 1,33 ms y no te va a cortar".
#
# datos en cola = appl_ptr - hw_ptr, leido de /proc/asound. Es la audio que la
# aplicacion tiene escrita por delante de lo que el hardware ya consumio: el
# margen para absorber un retraso de planificacion. Si el hardware consume mas
# de lo escrito se queda sin datos y se oye como warble, no como clic.
#
# Devuelve una sola linea clave=valor para que el panel la parsee sin regex
# sobre texto libre. La ventana de 0,3 s son ~150 muestras, suficiente para un
# p50 creible, y la sonda tarda ~330 ms: entra comoda en un Timer de 3 s.
#
# Solo lectura. No toca force-quantum ni ningun ajuste.
SONDA=/usr/local/lib/lowlatency/alsa-cushion.sh

salud() {
    local outp outc pout pin colch star veredicto

    if [ ! -x "$SONDA" ]; then
        echo "salida=0 entrada=0 colchon=0.00 starvation=0.0 estado=sin-sonda"
        return 0
    fi

    # pcm0p primero: el veredicto sale del playback, que es el lado donde una
    # starvation se oye. pcm0c es informativo y va aparte.
    outp=$(ALSA_CARD="${ALSA_CARD:-card2}" "$SONDA" pcm0p sub0 0.3 salud 2>/dev/null)
    outc=$(ALSA_CARD="${ALSA_CARD:-card2}" "$SONDA" pcm0c sub0 0.3 salud-c 2>/dev/null)

    # "buffer : N frames   periodo: 64 (1.33 ms)"
    pout=$(printf '%s\n'  "$outp" | sed -n 's/.*periodo *: *\([0-9]*\).*/\1/p' | head -1)
    pin=$(printf '%s\n'   "$outc" | sed -n 's/.*periodo *: *\([0-9]*\).*/\1/p' | head -1)
    # "colchon     : p50=254 ... (5.29 ms a 48 kHz)"
    colch=$(printf '%s\n' "$outp" | sed -n 's/.*colchon.*(\([0-9.]*\) ms a.*/\1/p' | head -1)
    # "sin datos   : 0/11341 muestras (0.0%)"
    star=$(printf '%s\n'  "$outp" | sed -n 's/.*sin datos *: *[0-9]*\/[0-9]* muestras (\([0-9.]*\)%).*/\1/p' | head -1)

    [ -n "$pout" ] || pout=0
    [ -n "$pin" ]  || pin=0

    # Sin ningun PCM abierta no hay periodo que leer y no hay nada que medir.
    if [ "$pout" = 0 ] && [ "$pin" = 0 ]; then
        echo "salida=0 entrada=0 colchon=0.00 starvation=0.0 estado=sin-audio"
        return 0
    fi

    [ -n "$colch" ] || colch=0
    [ -n "$star" ]  || star=0

    # margen = colchon / periodo, ambos en ms (periodo en frames / 48). Por
    # debajo de 1,5x el hardware no tiene nada para absorber un retraso del
    # scheduler. Starvation >= 1% manda sobre todo lo demas: ya se perdio audio.
    veredicto=sano
    if awk "BEGIN{exit !($star >= 1.0)}"; then
        veredicto=riesgo
    elif [ "$pout" -gt 0 ] && awk "BEGIN{exit !($colch * 48 / $pout < 1.5)}"; then
        veredicto=borde
    fi

    echo "salida=$pout entrada=$pin colchon=$colch starvation=$star estado=$veredicto"
}

# Se mira force-quantum y no el quantum

# efectivo: esperar a que clock.quantum llegue al valor pedido nunca pasa con
# REAPER abierto, y el status terminaba mintiendo con un "quedo en 128, pedia
# 32" que en realidad no era un fallo sino el comportamiento esperado.
esperar() {
    local objetivo="$1" i v
    for i in $(seq 1 20); do
        v=$(forzado)
        [ "$v" = "$objetivo" ] && return 0
        sleep 0.25
    done
    return 1
}

aplicar() {
    local n="${1:-}"
    case " $VALIDES " in
        *" $n "*) ;;
        *)
            echo "valor invalido: '${n:-<vacio>}'  (validos: $VALIDES)" >&2
            estado "error: valor invalido '${n:-vacio}'"
            return 2
            ;;
    esac

    if [ "$(forzado)" = "$n" ]; then
        echo "ya estaba en $n, sin cambios" >&2
        estado "ok $n sin-cambios"
        echo "$n"
        return 0
    fi

    if ! pw-metadata -n settings 0 clock.force-quantum "$n" >&2; then
        echo "pw-metadata fallo" >&2
        estado "error: no se pudo aplicar $n"
        return 3
    fi

    if [ "$n" = 0 ]; then
        estado "ok Auto · PipeWire (grafo en $(efectivo))"
        echo "$(efectivo)"
        return 0
    fi

    if ! esperar "$n"; then
        echo "aviso: no se pudo confirmar, quedo en $(forzado)" >&2
        estado "aviso: quedo en $(forzado), pedia $n"
        echo "$(efectivo)"
        return 0
    fi

    # El status lleva los periodos reales del driver, que son los numeros que le
    # importan al usuario para latencia, en vez del quantum del grafo. Se
    # reportan los dos lados por separado porque al grabar hay dos buffers en el
    # camino: microfono -> REAPER -> auriculares. La entrada solo aparece si hay
    # un micro abierto, que es lo normal solo mientras se graba.
    p=$(periodo)
    e=$(periodo_entrada)
    base="ok $n"
    if [ -n "$p" ] && [ "$p" != 0 ]; then
        base="$base · salida $(awk "BEGIN{printf \"%.2f\", $p/48}") ms"
    fi
    if [ -n "$e" ] && [ "$e" != 0 ]; then
        base="$base · entrada $(awk "BEGIN{printf \"%.2f\", $e/48}") ms"
    fi
    estado "$base"
    echo "$n"
}

case "${1:-get}" in
get)
    v=$(efectivo)
    if [ -z "$v" ]; then
        echo "pipewire no responde (XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR)" >&2
        exit 1
    fi
    echo "$v"
    ;;

set)
    aplicar "${2:-}"
    ;;

auto)
    aplicar 0
    ;;

forzado)
    forzado
    ;;

# Periodos reales del driver, en frames, para que el panel los muestre en vivo.
# Solo lectura: no tocan force-quantum ni el estado. Si el dispositivo esta
# cerrado no hay nada que leer y se imprime vacio, que el panel sabe omitir.
salida)
    periodo
    ;;

entrada)
    periodo_entrada
    ;;

salud)
    salud
    ;;

*)
    echo "uso: $0 {get|set <${VALIDES// /|}>|auto|forzado|salida|entrada|salud}" >&2
    exit 2
    ;;
esac
