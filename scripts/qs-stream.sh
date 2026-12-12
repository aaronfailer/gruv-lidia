#!/usr/bin/env bash
# Control de Sunshine (servicio de usuario) + Tailscale para el widget Stream*
# de la barra izquierda de Quickshell.
#
#   qs-stream.sh status   -> imprime KEY=valor con el estado real
#   qs-stream.sh on       -> enciende ambos y vuelve a imprimir status
#   qs-stream.sh off      -> apaga ambos y vuelve a imprimir status
#
# Contrato de salida (lo parsea StreamStore.qml):
#   SUNSHINE=active|inactive|activating|failed|...
#   SUNSHINE_ERR=<primera linea del error de systemctl, vacia si no hubo>
#   TAILSCALE=up|down
#   TAILSCALE_ERR=<idem>
#   STREAM=yes|no        (transmision Moonlight en curso)
#   PEER=yes|no          (par de la tailnet con trafico reciente)
#   TAILIP=<ip v4 de la tailnet, vacia si no hay>
#
# Overrides solo para el selftest (Quickshell nunca los setea):
#   QS_STREAM_UNIT=otra-unidad.service  -> unidad distinta a la de sunshine
#   QS_STREAM_TS=0                      -> no escribe en tailscale (lee igual)
set -u

UNIT="${QS_STREAM_UNIT:-app-dev.lizardbyte.app.Sunshine.service}"
TOUCH_TS="${QS_STREAM_TS:-1}"

# ------------------------------------------------------------------ estado

sunshine_state() {
    # is-active sale con codigo 3 en "inactive", asi que el `||` tipico agregaba
    # una linea "unknown" de mas y rompia el parseo del widget.
    local s
    s=$(systemctl --user is-active "$UNIT" 2>/dev/null) || true
    if [ -z "$s" ]; then echo "unknown"; else echo "$s"; fi
}

# WantRunning es la unica senal fiable de `tailscale down`: BackendState sigue
# en "Running" igual, porque el daemon sigue vivo, solo desconectado.
tailscale_state() {
    local prefs
    if ! tailscale status --json >/dev/null 2>&1; then
        echo "down"
        return
    fi
    prefs=$(tailscale debug prefs 2>/dev/null) || { echo "down"; return; }
    if printf '%s' "$prefs" | grep -q '"WantRunning": false'; then
        echo "down"
    else
        echo "up"
    fi
}

# Transmision en curso = RTP conectado (UDP 47998-48000) o el flujo de control
# (TCP 47984/47989/48010) con un par que no sea localhost. Abierta la web UI en
# esta maquina no cuenta: por eso se filtra loopback.
stream_state() {
    if ss -Huan 2>/dev/null | awk '$1 == "ESTAB"' | grep -qE ':4799[89]|:48000'; then
        echo "yes"
        return
    fi
    if ss -Htan state established 2>/dev/null \
        | grep -vE '127\.0\.0\.1|\[::1\]|::1:' \
        | grep -qE ':47984|:47989|:48010'; then
        echo "yes"
        return
    fi
    echo "no"
}

# Un peer "Active" significa trafico reciente con la tailnet: si alguien esta
# usando la PC desde afuera, desactivar la deja sin camino de vuelta.
peer_state() {
    tailscale status --json 2>/dev/null | python3 -c '
import json, sys
try:
    d = json.load(sys.stdin)
except Exception:
    sys.exit(1)
for p in (d.get("Peer") or {}).values():
    if p.get("Active"):
        sys.exit(0)
sys.exit(1)
' && echo "yes" || echo "no"
}

tail_ip() {
    tailscale ip -4 2>/dev/null | head -n1 | tr -d ' '
}

print_status() {
    echo "SUNSHINE=${SUNSHINE_VAL}"
    echo "SUNSHINE_ERR=${SUNSHINE_ERR}"
    echo "TAILSCALE=${TAILSCALE_VAL}"
    echo "TAILSCALE_ERR=${TAILSCALE_ERR}"
    echo "STREAM=${STREAM_VAL}"
    echo "PEER=${PEER_VAL}"
    echo "TAILIP=${TAILIP_VAL}"
}

collect() {
    SUNSHINE_VAL=$(sunshine_state)
    TAILSCALE_VAL=$(tailscale_state)
    STREAM_VAL=$(stream_state)
    PEER_VAL=$(peer_state)
    TAILIP_VAL=$(tail_ip)
}

# ---------------------------------------------------------------- acciones

do_on() {
    SUNSHINE_ERR=$(systemctl --user start "$UNIT" 2>&1) || true
    if [ "$TOUCH_TS" = "1" ]; then
        TAILSCALE_ERR=$(tailscale up 2>&1 >/dev/null) || true
    fi
}

do_off() {
    # systemctl manda SIGTERM y sunshine persiste su estado (sunshine_state.json
    # se escribe al salir); nunca se mata con SIGKILL desde aca.
    SUNSHINE_ERR=$(systemctl --user stop "$UNIT" 2>&1) || true
    if [ "$TOUCH_TS" = "1" ]; then
        TAILSCALE_ERR=$(tailscale down 2>&1 >/dev/null) || true
    fi
}

SUNSHINE_ERR=""
TAILSCALE_ERR=""

case "${1:-status}" in
    status) ;;
    on)  do_on ;;
    off) do_off ;;
    *)   echo "uso: qs-stream.sh [status|on|off]"; exit 2 ;;
esac

collect
print_status
