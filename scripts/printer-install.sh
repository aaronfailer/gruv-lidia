#!/usr/bin/env bash
set -o pipefail
export LC_ALL=C

LOG="$HOME/.config/quickshell/logs/printer-install.log"
mkdir -p "$(dirname "$LOG")"
exec > >(tee -a "$LOG") 2>&1

C_RESET=$(tput sgr0); C_BOLD=$(tput bold); C_RED=$(tput setaf 1)
C_GRN=$(tput setaf 2); C_YEL=$(tput setaf 3); C_CYA=$(tput setaf 6)

info() { echo -e "${C_CYA}${C_BOLD}[INFO]${C_RESET} $*"; }
ok()   { echo -e "${C_GRN}${C_BOLD}[ OK ]${C_RESET} $*"; }
warn() { echo -e "${C_YEL}${C_BOLD}[!!]${C_RESET} $*"; }
err()  { echo -e "${C_RED}${C_BOLD}[ERR]${C_RESET} $*"; }
hr()   { printf '%s\n' "────────────────────────────────────────────────────────────────"; }

NEWLY_INSTALLED=0
SELECTED_QUEUE=""
SELECTED_URI=""
SELECTED_PPD=""
SELECTED_MODEL=""
HAS_DIAGNOSTIC=0

# lpadmin exige pertenecer al grupo lpadmin. Si el script lo lanza Quickshell
# no hay TTY para una contrasena interactiva: usa sudo -n o pkexec.
LPADMIN=(lpadmin)
if ! id -nG | tr ' ' '\n' | grep -qx lpadmin; then
    if sudo -n true 2>/dev/null; then
        LPADMIN=(sudo -n lpadmin)
    elif command -v pkexec >/dev/null 2>&1; then
        LPADMIN=(pkexec lpadmin)
    fi
fi

ask_yes_no() {
    local prompt="$1" default="${2:-n}" ans
    local ddisp
    case "$default" in
        s|S|y|Y) ddisp="S/n" ;;
        *) ddisp="s/N" ;;
    esac
    printf '%s [%s]: ' "$prompt" "$ddisp"
    read -r ans
    ans=$(echo "${ans:-$default}" | tr '[:upper:]' '[:lower:]')
    case "$ans" in s|si|y|yes) return 0 ;; *) return 1 ;; esac
}

check_internet() {
    timeout 4 bash -c 'cat < /dev/null > /dev/tcp/archlinux.org/80' 2>/dev/null
}

read_pause() {
    if [ -t 0 ]; then
        echo ""
        read -r -p "   Presioná Enter para cerrar esta ventana... " _
    fi
}

echo ""
hr
info "=============================================="
info "   Instalador de impresoras"
info "   $(date '+%d/%m/%Y %H:%M:%S')   $(hostname)"
info "=============================================="
hr

if ! command -v pacman >/dev/null 2>&1; then
    err "Este instalador está pensado para Arch Linux / derivados (pacman)."
    err "No se encontró pacman. No se puede continuar."
    exit 1
fi

info "Comprobando el servicio CUPS..."
if systemctl is-active cups >/dev/null 2>&1; then
    ok "CUPS está activo."
else
    warn "CUPS no está corriendo. Intentando iniciarlo (puede pedir contraseña)."
    sudo systemctl enable --now cups cups.socket 2>/dev/null
    sleep 1
    if systemctl is-active cups >/dev/null 2>&1; then
        ok "CUPS iniciado correctamente."
    else
        err "No se pudo iniciar CUPS."
        err "Prueba: sudo systemctl enable --now cups, o revisá 'journalctl -u cups'."
        exit 1
    fi
fi

info "=== Buscando impresoras en el equipo ==="
echo ""
echo "Dispositivos USB conectados:"
if command -v lsusb >/dev/null 2>&1; then
    lsusb 2>/dev/null | sed 's/^/   /'
else
    echo "   (lsusb no disponible; instalá usbutils)"
fi
echo ""
echo "Dispositivos de impresión vistos por CUPS (lpinfo -v):"
if command -v lpinfo >/dev/null 2>&1; then
    lpinfo -v 2>/dev/null | sed 's/^/   /' || echo "   (sin salida)"
else
    warn "lpinfo no disponible (el paquete 'cups' no está instalado)."
fi
echo ""

HAS_HP=0
USB_URI_VAL=""
NET_URIS=""

if command -v lsusb >/dev/null 2>&1; then
    if lsusb 2>/dev/null | grep -qiE "Hewlett-Packard|HP, Inc|03f0"; then
        HAS_HP=1
    fi
fi

# HPLIP suele anunciar primero el backend hp:/usb/... (es el que usa la cola
# HP_InkTank310); si no aparece, caemos al usb:// generico. Se conserva el
# URI tal cual (con %20) porque es lo que lpadmin necesita.
USB_URI_VAL=$(lpinfo -v 2>/dev/null | grep -oE 'hp:/usb/[^? ]+' | head -1 || true)
[ -z "$USB_URI_VAL" ] && USB_URI_VAL=$(lpinfo -v 2>/dev/null | grep -oE 'usb://[^? ]+' | head -1 || true)
NET_URIS=$(lpinfo -v 2>/dev/null | grep -iE "network|dnssd|ipp|socket" | head -5 || true)

hr
if [ -z "$USB_URI_VAL" ] && [ "$HAS_HP" -eq 0 ] && [ -z "$NET_URIS" ]; then
    err "No se detectó ninguna impresora."
    echo ""
    echo " Posibles causas y soluciones:"
    echo ""
    echo " ${C_YEL}1) Problema de cable / puerto USB${C_RESET}"
    echo "    Probá otro cable y otro puerto (idealmente directo, sin hub)."
    echo " ${C_YEL}2) La impresora está apagada o en reposo${C_RESET}"
    echo "    Encendela y esperá que termine su secuencia de inicio."
    echo " ${C_YEL}3) Interfaz USB desactivada en el menú de la impresora${C_RESET}"
    echo "    Algunas multifunción tienen una opción que deshabilita el USB."
    echo " ${C_YEL}4) El kernel no ve el equipo (cableado / energía)${C_RESET}"
    echo "    Revisá: dmesg | grep -iE 'usb|usblp|printer'"
    echo "    Recargar el módulo: sudo modprobe -r usblp && sudo modprobe usblp"
    echo " ${C_YEL}5) Es una impresora de red (Wi-Fi / Ethernet)${C_RESET}"
    echo "    Conectala a la red y verificá que tenga IP."
    echo "    Luego: sudo pacman -S --needed sane-airscan cups-ipp"
    echo "    y agregala con system-config-printer usando la URI ipp://IP/ipp/print"
    echo " ${C_YEL}6) Aparece en lsusb pero no en CUPS${C_RESET}"
    echo "    El kernel la ve pero falta el driver/PPD del fabricante."
    echo ""
    err "Revisá los puntos anteriores y volvé a ejecutar este instalador."
    exit 0
fi

ok "Se detectó al menos una impresora USB o de red."

info "=== Preparando dependencias (solo instala lo que falta) ==="
BASE_PKGS="cups ghostscript system-config-printer simple-scan sane"
TO_INSTALL=""
for p in $BASE_PKGS; do
    if ! pacman -Q "$p" >/dev/null 2>&1; then TO_INSTALL="$TO_INSTALL $p"; fi
done
if [ "$HAS_HP" -eq 1 ] && ! pacman -Q hplip >/dev/null 2>&1; then
    TO_INSTALL="$TO_INSTALL hplip"
fi

if [ -n "$TO_INSTALL" ]; then
    if ! check_internet; then
        warn "No hay conexión a internet y faltan paquetes por instalar:$TO_INSTALL"
        echo ""
        echo "   Sin internet no se pueden descargar los drivers/paquetes necesarios."
        echo "   Soluciones:"
        echo "     1) Conectá el equipo a internet y volvé a ejecutar este instalador."
        echo "     2) Si en este equipo la impresora ya se instaló antes, NO hace falta"
        echo "        internet: todo lo necesario ya está presente en el sistema."
        echo "     3) Si alguna vez se bajaron paquetes, podés intentar con el caché"
        echo "        de pacman (no ejecutes 'pacman -Sc') y el modo offline."
        echo ""
        if ! ask_yes_no "¿Continuar de todos modos (puede fallar la instalación)?" N; then
            err "Se detuvo porque no hay internet y faltan:$TO_INSTALL"
            err "Conectate a internet y volvé a ejecutar el instalador."
            echo ""
            echo "   Log completo en: $LOG"
            read_pause
            exit 0
        fi
        warn "Continuando sin internet: es probable que la descarga falle."
    fi
    info "Instalando paquetes faltantes:$TO_INSTALL"
    if sudo pacman -S --needed --noconfirm $TO_INSTALL; then
        ok "Paquetes instalados."
    else
        warn "Hubo un problema instalando algunos paquetes. Revisá pacman (¿sin internet?)."
        HAS_DIAGNOSTIC=1
    fi
else
    ok "Todas las dependencias ya están presentes."
    if ! check_internet; then
        info "Sin conexión a internet, pero no es un problema: todo lo ya está instalado."
    fi
fi

info "=== Estado actual de las colas CUPS ==="
EXISTING_LINES=$(lpstat -p 2>/dev/null || true)
if [ -n "$EXISTING_LINES" ]; then
    echo "$EXISTING_LINES" | sed 's/^/   /'
else
    echo "   (sin impresoras configuradas)"
fi

QUEUE_NAME=""

if [ -z "$USB_URI_VAL" ] && [ -n "$NET_URIS" ]; then
    warn "Es una impresora de red. La instalación completa requiere su URI IPP."
    echo "   URIs de red encontradas:"
    echo "$NET_URIS" | sed 's/^/   /'
    echo ""
    info "Agregala con system-config-printer (URI ipp://IP/ipp/print) y, para el"
    info "escáner, instalá sane-airscan. Puede ser automática con mDNS/IPP."
    msg_final="${C_YEL} Impresora de red: requiere configuración manual (IPP / sane-airscan).${C_RESET}"
    HAS_DIAGNOSTIC=1
    printf '%s\n' "$msg_final"
    exit 0
fi

if [ -z "$USB_URI_VAL" ]; then
    err "No se encontró impresora USB directa."
    exit 1
fi

SELECTED_URI="$USB_URI_VAL"
SELECTED_MODEL=$(printf '%s' "$USB_URI_VAL" | sed -E 's/\?.*$//' | sed -E 's#^(hp:/usb/|usb://)##' | tr '/' ' ' | tr '_' ' ' | sed 's/%20/ /g' | xargs)
echo ""
info "Modelo detectado: ${C_BOLD}$SELECTED_MODEL${C_RESET}"
echo "   URI: $SELECTED_URI"

norm() { echo "$1" | tr '[:upper:]' '[:lower:]' | tr -cd '[:alnum:]'; }

# La serie Ink Tank 310 tiene PPD propio. La busqueda generica por tokens a
# veces elige otro driver hpcups, asi que lo forzamos cuando el modelo coincide.
prefer_specific_ppd() {
    if echo "$SELECTED_MODEL" | grep -qiE 'ink.?tank.?310'; then
        local specific
        specific=$(lpinfo -m 2>/dev/null | grep -iE 'hp-ink_tank_310_series\.ppd' | head -1 || true)
        [ -n "$specific" ] && FIND_PPD="$specific"
    fi
}

MATCHED_QUEUE=""
if [ -n "$EXISTING_LINES" ]; then
    NMOD=$(norm "$SELECTED_MODEL")
    for q in $(echo "$EXISTING_LINES" | awk '/^printer/{print $2}'); do
        NQ=$(norm "$q")
        case "$NMOD" in
            *"$NQ"*) MATCHED_QUEUE="$q"; break ;;
        esac
        case "$NQ" in
            *"$NMOD"*) MATCHED_QUEUE="$q"; break ;;
        esac
    done
fi

if [ -n "$MATCHED_QUEUE" ]; then
    ok "Esta impresora ya está instalada como '$MATCHED_QUEUE'. Omito reinstalar."
    QUEUE_NAME="$MATCHED_QUEUE"
    SELECTED_QUEUE="$QUEUE_NAME"
else
    info "No hay cola existente para esta impresora."
    FIND_PPD=""
    if [ -n "$SELECTED_MODEL" ]; then
        FIND_PPD=$(lpinfo -m 2>/dev/null | grep -iE "$SELECTED_MODEL" | head -1 || true)
    fi
    if [ -z "$FIND_PPD" ]; then
        TOKENS=$(echo "$SELECTED_MODEL" | tr ' ' '|')
        FIND_PPD=$(lpinfo -m 2>/dev/null | grep -iE "hpcups" | grep -iE "$TOKENS" | head -1 || true)
        if [ -n "$FIND_PPD" ]; then
            info "No hubo PPD exacto; usaré el driver de HP más cercano:"
            echo "   $FIND_PPD"
        fi
    fi
    [ -z "$FIND_PPD" ] && FIND_PPD=$(lpinfo -m 2>/dev/null | grep -iE "hpcups" | head -1 || true)
    prefer_specific_ppd

    NEW_QUEUE="HP_$(echo "$SELECTED_MODEL" | tr ' -+' '__' | tr -s '_' | sed 's/[^a-zA-Z0-9_]//g' | head -c 40)"
    echo ""
    echo " Se instalará la siguiente impresora:"
    echo "   URI       : $SELECTED_URI"
    echo "   Modelo    : $SELECTED_MODEL"
    if [ -n "$FIND_PPD" ]; then
        echo "   PPD/Driver: $FIND_PPD"
    else
        echo "   PPD/Driver: (buscando uno compatible)"
    fi
    echo "   Cola      : $NEW_QUEUE"
    echo ""
    if ask_yes_no "¿Confirmar instalación?" S; then
        if [ -z "$FIND_PPD" ]; then
            warn "No se encontró un PPD exacto; probando con el driver genérico de HP."
            FIND_PPD=$(lpinfo -m 2>/dev/null | grep -iE "hpcups" | head -1 || true)
            prefer_specific_ppd
        fi
        if [ -z "$FIND_PPD" ]; then
            err "No hay ningún PPD de HP disponible (¿falta hplip?)."
            err "Solución: sudo pacman -S hplip, o usar hp-setup."
            msg_final="${C_RED} No hay driver (PPD) para este modelo. Revisar hplip / hp-setup.${C_RESET}"
            HAS_DIAGNOSTIC=1
        else
            if "${LPADMIN[@]}" -p "$NEW_QUEUE" -E -v "$SELECTED_URI" -m "$FIND_PPD"; then
                ok "Cola '$NEW_QUEUE' creada."
                QUEUE_NAME="$NEW_QUEUE"
                SELECTED_QUEUE="$NEW_QUEUE"
                SELECTED_PPD="$FIND_PPD"
                NEWLY_INSTALLED=1
            else
                err "lpadmin falló al crear la cola (¿permisos?)."
                msg_final="${C_RED} No se pudo crear la cola CUPS. Agregá al usuario al grupo lpadmin o habilitá sudo/pkexec.${C_RESET}"
                HAS_DIAGNOSTIC=1
            fi
        fi
    else
        echo "Instalación cancelada."
        exit 0
    fi
fi

CUR_DEF=$(lpstat -d 2>/dev/null | sed 's/.*: //' | tr -d ' ')
if [ -z "$CUR_DEF" ] || echo "$CUR_DEF" | grep -qi "no system default destination"; then
    if [ -n "$QUEUE_NAME" ]; then
        "${LPADMIN[@]}" -d "$QUEUE_NAME"
        ok "Establecida '$QUEUE_NAME' como predeterminada."
    fi
else
    ok "Impresora predeterminada conservada: '$CUR_DEF'."
fi

info "=== Verificación del escáner ==="
if command -v scanimage >/dev/null 2>&1; then
    SCAN_OK=0
    if scanimage -L 2>/dev/null | grep -qiE "hpaio|scanner"; then
        SCAN_OK=1
    fi
    if [ "$SCAN_OK" -eq 1 ]; then
        ok "Escáner detectado:"
        scanimage -L 2>/dev/null | sed 's/^/    /'
    else
        warn "El escáner no aparece. Verificando backend SANE de HP..."
        sudo mkdir -p /etc/sane.d/dll.d
        echo "hpaio" | sudo tee /etc/sane.d/dll.d/hpaio >/dev/null
        ok "Backend hpaio activado en /etc/sane.d/dll.d/hpaio"
        if ! scanimage -L 2>/dev/null | grep -qiE "hpaio|scanner"; then
            warn "El módulo 'usblp' suele bloquear el escáner de HP."
            if ask_yes_no "¿Quitar el módulo usblp ahora (recomendado)?" S; then
                sudo modprobe -r usblp 2>/dev/null
                sleep 2
                if scanimage -L 2>/dev/null | grep -qiE "hpaio|scanner"; then
                    ok "Escáner funcionando después de quitar usblp."
                    echo "   Para que no vuelva a pasar, bloquearlo:"
                    echo "       echo 'blacklist usblp' | sudo tee /etc/modprobe.d/usblp.conf"
                else
                    warn "El escáner sigue sin detectarse."
                    echo "  Causas probables:"
                    echo "    - Cable/puerto (probá otro) o escáner apagado/atascado en el panel"
                    echo "    - Permisos udev / grupo 'scanner'"
                    echo "    - Algunas HP exigen desactivar el escáner en su menú y reiniciarla"
                    msg_final="${C_RED} Escáner sin detectar tras los pasos automáticos.${C_RESET}"
                    HAS_DIAGNOSTIC=1
                fi
            fi
        fi
    fi
else
    warn "scanimage no está presente; instalando sane."
    sudo pacman -S --needed --noconfirm sane >/dev/null 2>&1
fi

hr
info "=== RESUMEN FINAL ==="
echo ""
if [ -n "$QUEUE_NAME" ]; then
    echo "  Cola CUPS       : $QUEUE_NAME"
    echo "  Modelo          : $SELECTED_MODEL"
    echo "  URI             : $SELECTED_URI"
    if [ -n "$SELECTED_PPD" ]; then echo "  Driver/PPD      : $SELECTED_PPD"; fi
    echo "  Predeterminada  : $(lpstat -d 2>/dev/null | sed 's/.*: //')"
    echo "  Estado cola     : $(lpstat -l -p "$QUEUE_NAME" 2>/dev/null | head -1)"
    echo ""
    echo "  Programas y utilidades disponibles:"
    echo "   - system-config-printer  configuración gráfica (predeterminada, colores, etc.)"
    echo "   - simple-scan            para escanear"
    echo "   - hp-toolbox             estado HP (tinta, cabezales, calibración)"
    echo "   - lp, lpstat, lpadmin    línea de comandos"
    echo "   - hp-scan / hp-uiscan    escaneado desde HPLIP"
    echo ""
    echo "  Paquetes de apoyo: cups · ghostscript · hplip · simple-scan ·"
    echo "                      system-config-printer · sane"
fi
echo ""
hr

if [ "$NEWLY_INSTALLED" -eq 1 ] && [ -n "$QUEUE_NAME" ]; then
    echo ""
    if ask_yes_no "¿Imprimir una página de prueba ahora?" N; then
        TMPF="/tmp/qs_print_test.txt"
        printf 'Página de prueba de impresora\nImpresora: %s\nFecha: %s\n' "$QUEUE_NAME" "$(date)" > "$TMPF"
        lp -d "$QUEUE_NAME" "$TMPF" 2>&1
        ok "Página de prueba enviada. Revisá la impresora."
    else
        info "Prueba de impresión omitida."
    fi
fi

echo ""
if [ "$HAS_DIAGNOSTIC" -eq 1 ] && [ -n "$msg_final" ]; then
    err "Puntos pendientes de resolver:"
    printf '%s\n\n' "$msg_final"
fi

if [ -n "$QUEUE_NAME" ] && [ "$HAS_DIAGNOSTIC" -eq 0 ]; then
    echo ""
    ok "La impresora quedó instalada y funcionando (impresión + escaneo)."
    info "Desde el widget de la barra podés Imprimir, Escanear o cambiar la predeterminada."
elif [ "$HAS_DIAGNOSTIC" -eq 0 ] && [ -z "$QUEUE_NAME" ]; then
    warn "No quedó ninguna cola instalada, pero se registraron las causas."
fi

echo ""
read_pause
echo ""
echo " Fin del instalador. Log completo guardado en: $LOG"
exit 0