pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Item y no QtObject: QtObject no tiene default property, asi que los Process
// y Timer de abajo no se podrian declarar como hijos directos.
Item {
    id: root
    width: 0
    height: 0
    visible: false

    readonly property string dir: Quickshell.env("HOME") + "/.config/quickshell/scripts"
    // Lo escribe ServiceWidget al abrirse el panel. Con el panel cerrado los
    // timers se detienen y el store no cuesta nada.
    property bool active: false

    // ---------------------------------------------------------------- datos
    // units solo se reemplaza cuando cambia el carril lento (60s o al
    // arrancar/detener). Los campos numericos se mutan en sitio cada tick y
    // las bindings se refrescan con tick. Si se reasignara units cada segundo,
    // el ListView se reconstruiria y perderias el scroll y el hover.
    property var units: []
    property var meta: ({})
    property var bootChain: []
    property var loose: []
    property int sysCount: 0
    property int usrCount: 0
    property int aggregatorCount: 0
    property string selected: ""
    property bool ready: false

    // Se incrementa en cada muestra del carril rapido. Los delegates lo leen
    // dentro de sus bindings para repintarse sin reconstruir la lista.
    property int tick: 0
    property int nproc: 1
    property string lastSample: ""
    property string lastGpuSample: ""
    property string lastNetSample: ""
    property int dupKeys: 0

    // Historial corto por unidad y recurso para la minitendencia del detalle.
    // Se llena con la muestra instantanea de cada carril (1s RAM/CPU/disco,
    // 5s red, 3s GPU) y se lee con tick, igual que el resto de las bindings.
    readonly property int sparkMax: 24
    property var sparkHist: ({})

    // Orden activo. "none" = sin ordenar, mantiene agrupado por scope.
    property string sortKey: "none"
    readonly property var sortKeys: ["ram", "cpu", "gpu", "disk", "net"]

    function sortAvailable(k) {
        // DISCO viene de /proc/<pid>/io y RED de IPIngressBytes/IPEgressBytes
        // (cgroup v2 no expone net/dev por unidad, por eso IPAccounting).
        return k === "ram" || k === "cpu" || k === "gpu" || k === "disk" || k === "net"
    }

    function blockUnavailable(k) {
        // DISCO y RED si se miden, pero la explicacion sigue siendo util: sus
        // contadores vienen de /proc/<pid>/io y de IPAccounting, no de cgroups,
        // y tienen una cadencia mas lenta que RAM/CPU.
        if (k === "disk")
            return "DISCO: tasa por proceso leida de /proc/<pid>/io (ventana de 5 muestras)."
        if (k === "net")
            return "RED: IPIngressBytes/IPEgressBytes por unidad (solo sistema, cada 5s)."
        return ""
    }

    readonly property int riskCritical: 0
    readonly property int riskCaution: 1
    readonly property int riskSafe: 2

    function riskLabel(r) {
        if (r === riskCritical) return "CRITICO"
        if (r === riskCaution) return "PRECAUCION"
        return "SEGURO"
    }

    function riskColor(r) {
        if (r === riskCritical) return Theme.accentRedBright
        if (r === riskCaution) return Theme.accentYellow
        return Theme.accentBlueBright
    }

    // Una unidad que solo agrupa a otras no es un servicio: user@1000.service
    // pesa 8.9 GB de RAM pero son todos sus hijos juntos, y si entrara al
    // ranking seria el primero siempre, diciendo algo que no es cierto.
    function isAggregator(name) {
        return /^user@\d+\.service$/.test(name) || /\.slice$/.test(name) || /\.scope$/.test(name)
    }

    function keyOf(scope, name) {
        return (scope === "system" ? "s" : "u") + ":" + name
    }

    function riskOf(u) {
        if (!u) return riskSafe
        const n = u.name
        // Bloqueado: sin esto se cae el escritorio o la maquina.
        if (/^systemd[-.]/.test(n)) return riskCritical
        if (/^dbus[-:.]/.test(n)) return riskCritical
        if (/^user@\d+\.service$/.test(n)) return riskCritical
        if (/^polkit\.service$/.test(n)) return riskCritical
        if (/^rtkit/.test(n)) return riskCritical
        if (/^accounts?-daemon\.service$/.test(n)) return riskCritical
        if (/^NetworkManager\.service$/.test(n)) return riskCritical
        if (/^pipewire(-pulse)?\.service$/.test(n)) return riskCritical
        if (/^wireplumber\.service$/.test(n)) return riskCritical
        if (/^xdg-(desktop-)?portal/.test(n)) return riskCritical
        if (/^xdg-permission-store\.service$/.test(n)) return riskCritical
        if (/^at-spi/.test(n)) return riskCritical
        // Sin el gestor de sesion grafica o la fuente de estado de energia se
        // cae el escritorio o dejan de funcionar los perfiles/baterias.
        if (/^(gdm|sddm|lightdm|plasmalogin)/.test(n)) return riskCritical
        if (/^upower\.service$/.test(n)) return riskCritical
        // Esta en el grafo de graphical.target pero no es plomería crítica.
        if (bootChain.indexOf(n) >= 0) return riskCaution
        return riskSafe
    }

    function reasonOf(u) {
        if (!u) return ""
        if (u.name === "tailscaled.service")
            return "Si lo detenés perdés el acceso remoto por Moonlight."
        // La unidad viva de sunshine es la del paquete (ver StreamStore.qml):
        // la propia sunshine.service quedo como duplicado y no corre mas.
        if (u.name === "app-dev.lizardbyte.app.Sunshine.service")
            return "Dejás de poder transmitir a la tablet."
        const r = riskOf(u)
        if (r === riskCritical)
            return "Infraestructura del sistema o de tu sesión: detenerlo rompe el escritorio o el arranque. Sin botón a propósito."
        if (r === riskCaution)
            return "Está en la cadena de arranque de graphical.target, pero no es indispensable para el escritorio."
        if (u.scope === "system")
            return "No participa del arranque: se puede detener, pero pide autenticación de administrador."
        return "No participa del arranque: se puede detener sin romper la sesión."
    }

    function ownerPkg(u) {
        if (!u) return ""
        if (u.fragmentPath && meta[u.fragmentPath]) return meta[u.fragmentPath]
        if (u.execPath && meta[u.execPath]) return meta[u.execPath]
        return ""
    }

    function ownerLabel(u) {
        if (!u) return ""
        const p = ownerPkg(u)
        if (p) return p
        if (!u.fragmentPath || u.fragmentPath === "")
            return "transitorio (D-Bus)"
        if (u.fragmentPath.indexOf(Quickshell.env("HOME")) === 0)
            return "propio, sin paquete"
        return "sin paquete"
    }

    function ownerKind(u) {
        if (!u) return ""
        const p = ownerPkg(u)
        if (p) return "paquete"
        if (!u.fragmentPath || u.fragmentPath === "") return "activado por D-Bus"
        if (u.fragmentPath.indexOf(Quickshell.env("HOME")) === 0) return "definido por vos"
        return "sin dueño"
    }

    // ------------------------------------------------------------ formateo
    function fmtBytes(b, has) {
        if (has === false || b === undefined || b === null || b < 0) return "-"
        if (b < 1024) return b + "B"
        if (b < 1048576) return (b / 1024).toFixed(0) + "K"
        if (b < 1073741824) return (b / 1048576).toFixed(1) + "M"
        return (b / 1073741824).toFixed(2) + "G"
    }

    function fmtPct(v, has) {
        if (has === false || v === undefined || v === null || v < 0) return "-"
        if (v >= 10) return v.toFixed(0) + "%"
        return v.toFixed(1) + "%"
    }

    // Tasa de bytes por segundo. El valor crudo de /proc/PID/io es un
    // acumulado, asi que la unidad necesita el sufijo "/s" para que no se
    // confunda con un total.
    function fmtRate(b, has) {
        if (has === false || b === undefined || b === null || b < 0) return "-"
        if (b < 1024) return b + "B/s"
        if (b < 1048576) return (b / 1024).toFixed(0) + "K/s"
        if (b < 1073741824) return (b / 1048576).toFixed(1) + "M/s"
        return (b / 1073741824).toFixed(2) + "G/s"
    }

    // El valor por el que se ordena. -1 = sin dato, va al final de la lista en
    // vez de quedar primer lugar con un cero que no significa nada.
    function sortValue(u) {
        if (!u) return -1
        if (sortKey === "ram") return u.ramBytes
        if (sortKey === "cpu") return u.cpuPct
        if (sortKey === "gpu") return u.gpuAct
        if (sortKey === "disk") return u.diskBps
        if (sortKey === "net") return u.netRxBps + u.netTxBps
        // Sin chip activo la barra de cada fila muestra CPU: es el recurso que
        // mas cambia y asi se ve consumo en vivo sin tener que elegir un chip.
        return u.cpuPct
    }

    function byKey(k) {
        if (k === "") return null
        for (let i = 0; i < units.length; i++) {
            if (units[i].key === k) return units[i]
        }
        return null
    }

    function byName(n) {
        if (n === "") return null
        for (let i = 0; i < units.length; i++) {
            if (units[i].name === n) return units[i]
        }
        return null
    }

    function parseBootChain(text) {
        const out = []
        const lines = text.split("\n")
        for (let i = 0; i < lines.length; i++) {
            const t = lines[i].trim()
            if (t === "" || t.indexOf("###") === 0) continue
            if (t.indexOf(".service") < 0) continue
            out.push(t)
        }
        bootChain = out
    }

    // =====================================================================
    // Fase 2: acciones. Las unidades de usuario van directo con systemctl
    // --user. Las de sistema van por pkexec: el agente de polkit de la sesion
    // pide la clave, timeout corta la espera si no se responde.
    // =====================================================================
    property string actionUnit: ""
    property string actionKey: ""
    property string actionMsg: ""
    property bool actionOk: false
    property bool actionUndoable: false
    property bool actionVisible: false

    function shellQuote(s) {
        return "'" + String(s).replace(/'/g, "'\\''") + "'"
    }

    function canStop(u) {
        if (!u) return false
        if (riskOf(u) === riskCritical) return false
        return u.scope === "user" || u.scope === "system"
    }

    function blockReason(u) {
        if (!u) return ""
        if (riskOf(u) === riskCritical) return "bloqueado"
        return ""
    }

    // Que se rompe concretamente en ESTA maquina, no una frase generica.
    function consequenceOf(u) {
        if (!u) return ""
        switch (u.name) {
        case "app-dev.lizardbyte.app.Sunshine.service":
            return "Dejas de transmitir. Si estas mirando esto desde la tablet, perdes la conexion."
        case "gvfs-daemon.service":
            return "Lo usa tu FilePanel: el explorador de archivos puede dejar de montar volumenes."
        case "gvfs-metadata.service":
            return "Lo usa tu FilePanel para leer metadatos."
        case "swaync.service":
            return "Dejan de llegar las notificaciones."
        case "dconf.service":
            return "Se reinician las preferencias guardadas de las apps."
        case "gamemoded.service":
            return "Los juegos pierden el perfil de rendimiento."
        case "flatpak-portal.service":
            return "Los flatpak pierden acceso a archivos y portals."
        case "flatpak-session-helper.service":
            return "Los flatpak pueden fallar al abrir dialogos o archivos."
        case "xdg-document-portal.service":
            return "Los accesos a documentos de otras apps pueden fallar."
        }
        return "Se reinicia solo en el proximo uso."
    }

    function stopUnit(u) {
        if (!canStop(u)) return
        actProc.verb = "stop"
        actProc.unit = u.name
        actProc.scope = u.scope
        actProc.running = true
    }

    // El boton "revertir" guarda la clave (scope + nombre), no el nombre
    // pelado: hay unidades con el mismo nombre en sistema y en sesion.
    // Despues de un stop la unidad NO sigue en `units` (el carril lento solo
    // lista --state=running), asi que la clave se parsea aunque no este.
    function startUnit(key) {
        const k = String(key)
        const u = byKey(k) || byName(k)
        const scope = u ? u.scope : (k.indexOf("s:") === 0 ? "system" : "user")
        const name = u ? u.name : k.replace(/^[su]:/, "")
        if (name === "") return
        // Solo se puede revertir lo que se pudo detener.
        if (u && !canStop(u)) return
        if (riskOf({ name: name }) === riskCritical) return
        actProc.verb = "start"
        actProc.unit = name
        actProc.scope = scope
        actProc.running = true
    }

    Process {
        id: actProc
        property string unit: ""
        property string scope: "user"
        property string verb: "stop"
        command: ["bash", "-c", actProc.scope === "system"
            ? "/usr/bin/timeout 90 /usr/bin/pkexec /usr/bin/systemctl " + actProc.verb + " "
              + root.shellQuote(actProc.unit) + " 2>&1"
            : "/usr/bin/systemctl --user " + actProc.verb + " "
              + root.shellQuote(actProc.unit) + " 2>&1"]
        stdout: StdioCollector {
            id: actOut
            waitForEnd: true
        }
        onExited: function(code) {
            const out = actOut.data.toString().trim()
            const rootWord = actProc.scope === "system" ? " (root)" : ""
            root.actionOk = (code === 0)
            root.actionUnit = actProc.unit
            root.actionKey = keyOf(actProc.scope, actProc.unit)
            if (root.actionOk) {
                root.actionMsg = (actProc.verb === "stop" ? "detenido" : "reiniciado") + rootWord
            } else if (code === 124) {
                root.actionMsg = "cancelado: expiro la autenticacion"
            } else if (code === 1 && out === "") {
                root.actionMsg = "cancelado o sin permiso"
            } else {
                const first = out.split("\n")[0]
                root.actionMsg = first !== "" ? first : ("fallo, codigo " + code)
            }
            root.actionUndoable = (actProc.verb === "stop" && root.actionOk)
            root.actionVisible = true
            undoTimer.restart()
            // La lista de unidades cambio: hay que recargar el carril lento.
            slowProc.running = true
            fastProc.running = true
        }
    }

    Timer {
        id: undoTimer
        interval: 12000
        repeat: false
        onTriggered: root.actionVisible = false
    }

    // =====================================================================
    // Carril rapido: cgroups, cada 1s. ~0.9ms medidos.
    // =====================================================================

    // Historial de CPU por clave: pares [microsegundos, nanosegundos] de los
    // ultimos 5 ticks, para derivar una tasa sobre 5s en vez de sobre 1s. Con
    // ventana de 1s el numero salta tanto que no se puede ni leer ni ordenar.
    property var cpuHist: ({})

    readonly property int histMax: 5

    // Tasa de UN solo intervalo, para la tendencia. rateFrom() usa la ventana
    // de 5 muestras porque el numero de orden salta menos; aca queremos justo
    // lo contrario: ver el cambio de este ultimo segundo.
    function deltaRate(h, perCpu) {
        if (!h || h.length < 2) return -1
        const a = h[h.length - 2]
        const b = h[h.length - 1]
        const dt = b[0] - a[0]
        if (dt <= 0) return -1
        const dv = b[1] - a[1]
        if (dv < 0) return -1
        // cpu.stat viene en nanosegundos y el reloj en microsegundos: ns/us
        // /10/nproc da el porcentaje. Los bytes vienen en bytes/us, asi que
        // hay que pasarlos a bytes/s con el factor 1e6.
        return perCpu ? (dv / dt) / 10 / nproc : (dv / dt) * 1000000
    }

    // sparkHist[key] = { ram:[], cpu:[], gpu:[], disk:[], net:[] }
    // Los valores son crudos (bytes/s, %, etc.); la escala se aplica al pintar.
    function pushSpark(key, metric, v) {
        let h = sparkHist[key]
        if (h === undefined) {
            h = { ram: [], cpu: [], gpu: [], disk: [], net: [] }
            sparkHist[key] = h
        }
        let a = h[metric]
        if (a === undefined) {
            a = []
            h[metric] = a
        }
        if (v >= 0) a.push(v)
        while (a.length > sparkMax) a.shift()
    }

    function sparkValue(key, metric, idx) {
        const h = sparkHist[key]
        if (!h) return 0
        const a = h[metric]
        if (!a || a.length === 0) return 0
        // Alineado a la derecha: la muestra mas nueva siempre en el ultimo slot.
        const i = idx - (sparkMax - a.length)
        if (i < 0 || i >= a.length) return 0
        return a[i]
    }

    function sparkFrac(key, metric, max, idx) {
        if (!(max > 0)) return 0
        const v = sparkValue(key, metric, idx)
        if (v < 0) return 0
        return Math.min(1, v / max)
    }

    function pushSample(k, tUs, ns) {
        let h = cpuHist[k]
        if (h === undefined) h = []
        h.push([tUs, ns])
        while (h.length > histMax) h.shift()
        cpuHist[k] = h
    }

    // pct = (dNano / dMicro) / 10 / nproc
    //
    // dNano/dMicro da nanosegundos por microsegundo; dividido por 10 y por los
    // 6 nucleos, es el porcentaje sobre el total de la maquina. Validado contra
    // /proc con un servicio que satura un nucleo: 16.25% reportados contra
    // 16.27% reales.
    //
    // Con ventana de 1s el numero salta tanto que no se puede ni leer ni
    // ordenar, por eso el historial de 5s.
    function rateFrom(k) {
        const h = cpuHist[k]
        if (h === undefined || h.length < 2) return -1
        const a = h[0]
        const b = h[h.length - 1]
        const dNs = b[1] - a[1]
        const dUs = b[0] - a[0]
        if (dUs <= 0) return -1
        if (dNs < 0) {
            // La unidad se reinicio y el contador volvio a cero. Una tasa
            // negativa no significa nada: se tira el historial y se arranca de
            // cero con esta sola muestra.
            h.length = 0
            h.push([b[0], b[1]])
            return -1
        }
        const v = (dNs / dUs) / 10 / nproc
        if (v > 400) return -1
        return v
    }

    // =====================================================================
    // Red: bytes acumulados de IPIngressBytes / IPEgressBytes. Solo hay dato
    // en las unidades de SISTEMA: el contador se adjunta en ese ambito y no en
    // el de usuario, medido con 1 MB reales en los dos casos (sistema dio
    // 1053472 de egress, usuario [no data], con el receptor confirmando
    // 1048576 bytes en ambos). Montar bpffs no lo cambia.
    // =====================================================================
    property var netHist: ({})

    function pushNetSample(k, tUs, rx, tx) {
        let h = netHist[k]
        if (h === undefined) h = []
        h.push([tUs, rx, tx])
        while (h.length > histMax) h.shift()
        netHist[k] = h
    }

    function parseNet(text) {
        const lines = text.split("\n")
        let tUs = 0
        for (let i = 0; i < lines.length; i++) {
            const l = lines[i].trim()
            if (l.indexOf("###NET") === 0) {
                tUs = parseInt(l.split("\t")[1], 10)
                lastNetSample = stamp(tUs)
                continue
            }
            if (l.indexOf("###ND") === 0) continue
            if (l === "" || tUs === 0) continue
            const f = l.split("\t")
            if (f.length < 3) continue
            const key = f[0]
            const rx = parseInt(f[1], 10)
            const tx = parseInt(f[2], 10)
            if (!(rx >= 0) || !(tx >= 0)) continue
            const u = byKey(key)
            if (!u) continue
            pushNetSample(key, tUs, rx, tx)
            const h = netHist[key]
            // Se necesitan dos muestras para una tasa; hasta entonces -1.
            if (h.length < 2) {
                u.netRxBps = -1
                u.netTxBps = -1
                u.netOk = false
                continue
            }
            const a = h[0]
            const b = h[h.length - 1]
            const dUs = b[0] - a[0]
            // Un acumulado que baja significa que la unidad se reinicio y el
            // contador volvio a cero. Restarlo daria una tasa negativa sin
            // sentido, asi que se descarta la ventana.
            if (dUs <= 0 || b[1] < a[1] || b[2] < a[2]) {
                h.length = 0
                h.push([b[0], b[1], b[2]])
                u.netRxBps = -1
                u.netTxBps = -1
                u.netOk = false
                continue
            }
            // El reloj es en microsegundos: sin el factor 1e6 la tasa sale en
            // bytes/us y fmtRate la mostraba como 0B/s aunque hubiera trafico.
            u.netRxBps = ((b[1] - a[1]) / dUs) * 1000000
            u.netTxBps = ((b[2] - a[2]) / dUs) * 1000000
            u.netOk = true
            pushSpark(key, "net", u.netRxBps + u.netTxBps)
        }
    }

    // =====================================================================
    // Disco: bytes de bloque por unidad, acumulados desde el arranque, sacados
    // de /proc/<pid>/io. Misma ventana de 5 muestras que la CPU porque con una
    // ventana de 1s el numero salta tanto que no se puede leer ni ordenar.
    // =====================================================================
    property var diskHist: ({})

    function pushDiskSample(k, tUs, bytes) {
        let h = diskHist[k]
        if (h === undefined) h = []
        h.push([tUs, bytes])
        while (h.length > histMax) h.shift()
        diskHist[k] = h
    }

    // bytes/s = (dBytes / dMicrosegundos) * 1e6. Sin division por nucleos: a
    // diferencia de la CPU, el I/O no se reparte entre ellos.
    function diskRateFrom(k) {
        const h = diskHist[k]
        if (h === undefined || h.length < 2) return -1
        const a = h[0]
        const b = h[h.length - 1]
        const dBytes = b[1] - a[1]
        const dUs = b[0] - a[0]
        if (dUs <= 0) return -1
        if (dBytes < 0) {
            // El proceso murio y el pid se reutilizo, o la unidad se reinicio y
            // el acumulado volvio a cero. Una tasa negativa no significa nada.
            h.length = 0
            h.push([b[0], b[1]])
            return -1
        }
        return (dBytes / dUs) * 1000000
    }

    // Hora corta. toLocaleTimeString() mete el nombre de la zona horaria
    // entera ("11:04:36 p. m. hora estandar de Argentina") y aca solo hace
    // falta saber de cuando es la muestra.
    function stamp(tUs) {
        const d = new Date(tUs / 1000)
        const p = function (n) { return (n < 10 ? "0" : "") + n }
        return p(d.getHours()) + ":" + p(d.getMinutes()) + ":" + p(d.getSeconds())
    }

    // Edad de una muestra con formato HH:MM:SS, para saber si un carril lento
    // (GPU, red) sigue siendo reciente. Se reevalua con el tick de 1s.
    function ageOf(s) {
        if (!s) return "-"
        const p = s.split(":")
        if (p.length !== 3) return s
        const d = new Date()
        d.setHours(parseInt(p[0], 10), parseInt(p[1], 10), parseInt(p[2], 10), 0)
        const sec = Math.max(0, Math.round((Date.now() - d.getTime()) / 1000))
        if (sec < 60) return "hace " + sec + "s"
        return "hace " + Math.floor(sec / 60) + "m"
    }

    function parseFast(raw) {
        const lines = raw.split("\n")
        let tUs = 0
        let dups = 0
        for (let i = 0; i < lines.length; i++) {
            const ln = lines[i]
            if (ln.indexOf("###FAST\t") === 0) {
                tUs = parseInt(ln.substring(8), 10)
                continue
            }
            if (ln.indexOf("###DUP\t") === 0) { dups = 1; continue }
            if (ln.trim() === "") continue
            const f = ln.split("\t")
            if (f.length < 4) continue
            const key = f[0]
            const u = byKey(key)
            if (!u) continue          // unidad nueva todavia no conocida
            const ram = parseInt(f[1], 10)
            const cpu = parseInt(f[2], 10)
            u.ramBytes = ram
            u.ramOk = ram >= 0
            if (ram >= 0) pushSpark(key, "ram", ram)
            if (cpu >= 0) {
                pushSample(key, tUs, cpu)
                pushSpark(key, "cpu", deltaRate(cpuHist[key], true))
            }
            u.pids = f[3] === "" ? [] : f[3].split(",")
            u.cpuPct = rateFrom(key)
            // 5º campo: I/O de disco acumulado. -1 cuando la unidad no tiene
            // ningun pid legible, que es distinto de "no escribe nada" (0).
            if (f.length >= 5) {
                const dsk = parseInt(f[4], 10)
                if (dsk >= 0) {
                    pushDiskSample(key, tUs, dsk)
                    pushSpark(key, "disk", deltaRate(diskHist[key], false))
                }
                u.diskBps = diskRateFrom(key)
                u.diskOk = dsk >= 0
            }
        }
        if (dups > 0) dupKeys = dups
        lastSample = stamp(tUs)
        applyGpuToUnits()
        tick++
    }

    // =====================================================================
    // Carril GPU: bajo demanda cada 3s. ~59ms medidos.
    // =====================================================================
    property var gpuByPid: ({})

    function parseGpu(raw) {
        const lines = raw.split("\n")
        const m = {}
        for (let i = 0; i < lines.length; i++) {
            const ln = lines[i]
            if (ln.indexOf("###GPU\t") === 0) {
                lastGpuSample = stamp(parseInt(ln.substring(7), 10))
                continue
            }
            if (ln.trim() === "") continue
            const f = ln.split("\t")
            if (f.length < 5) continue
            m[f[0]] = {
                sm: parseInt(f[1], 10),
                bw: parseInt(f[2], 10),
                enc: parseInt(f[3], 10),
                vram: parseInt(f[4], 10)
            }
        }
        gpuByPid = m
        applyGpuToUnits()
        // Solo aca, no en applyGpuToUnits(): esa funcion se llama tambien en
        // cada tick rapido y duplicaria muestras de una fuente que tarda 3s.
        for (let i = 0; i < units.length; i++)
            pushSpark(units[i].key, "gpu", units[i].gpuAct)
        tick++
    }

    // Se atribuyen TODOS los pids de la unidad, no solo el MainPID: un
    // servicio puede tener varios procesos en la GPU y quedarse solo con el
    // principal subreportaria.
    function applyGpuToUnits() {
        for (let i = 0; i < units.length; i++) {
            const u = units[i]
            if (!u.pids || u.pids.length === 0) {
                u.gpuSm = 0; u.gpuEnc = 0; u.gpuBw = 0; u.gpuVram = -1; u.gpuAct = 0
                continue
            }
            let sm = 0, enc = 0, bw = 0, vram = 0, anyVram = false
            for (let j = 0; j < u.pids.length; j++) {
                const g = gpuByPid[u.pids[j]]
                if (!g) continue
                sm += g.sm; enc += g.enc; bw += g.bw
                if (g.vram >= 0) { vram += g.vram; anyVram = true }
            }
            u.gpuSm = sm
            u.gpuEnc = enc
            u.gpuBw = bw
            u.gpuVram = anyVram ? vram : -1
            // "consumo de GPU" = trabajo hecho (shader + encoder). La VRAM es
            // ocupacion, no uso: un proceso puede tener 198 MiB dessus y no
            // estar usando nada, o al reves.
            u.gpuAct = sm + enc
        }
    }

    function gpuLabel(u) {
        if (!u) return "-"
        if (u.gpuAct === 0 && u.gpuVram < 0) return "-"
        const parts = []
        if (u.gpuAct > 0) parts.push(u.gpuAct + "%")
        if (u.gpuVram >= 0) parts.push(u.gpuVram + "M")
        return parts.join(" ")
    }

    // =====================================================================
    // Carril lento: metadatos, cada 60s.
    // =====================================================================
    function parseSlow(raw) {
        const lines = raw.split("\n")
        let section = ""
        const sys = []
        const usr = []
        const looseRows = []
        let sysN = 0, usrN = 0, agg = 0

        for (let i = 0; i < lines.length; i++) {
            const ln = lines[i]
            if (ln.indexOf("###") === 0) {
                section = ln.substring(3).split("\t")[0]
                continue
            }
            if (ln.trim() === "") continue

            if (section === "LOOSE") {
                const p = ln.split("\t")
                if (p.length >= 3)
                    looseRows.push({ pid: p[0], rss: parseInt(p[1], 10), comm: p[2] })
                continue
            }

            const f = ln.split("\t")
            if (f.length < 9) continue
            const isSys = (section === "SYS")
            if (isSys) sysN++; else usrN++
            if (isAggregator(f[0])) { agg++; continue }
            const u = {
                key: isSys ? ("s:" + f[0]) : ("u:" + f[0]),
                name: f[0],
                description: f[1],
                activeState: f[2],
                subState: f[3],
                unitFileState: f[4],
                mainPid: f[5],
                fragmentPath: f[6],
                execPath: f[7],
                controlGroup: f[8],
                scope: isSys ? "system" : "user",
                // Los que vienen del carril rapido. Se inicializan a "sin
                // dato" (-1) y no a cero, para no ordenar de mentira antes de
                // que llegue la primera lectura.
                ramBytes: -1,
                ramOk: false,
                cpuPct: -1,
                pids: [],
                diskBps: -1,
                diskOk: false,
                netRxBps: -1,
                netTxBps: -1,
                netOk: false,
                gpuSm: 0,
                gpuEnc: 0,
                gpuBw: 0,
                gpuVram: -1,
                gpuAct: 0
            }
            if (isSys) sys.push(u)
            else usr.push(u)
        }

        sysCount = sysN
        usrCount = usrN
        aggregatorCount = agg
        loose = looseRows
        units = sys.concat(usr)
        ready = units.length > 0
        if (selected !== "" && byKey(selected) === null) selected = ""
        // El historial se RECORTA pero no se vacia: si se reiniciara cada
        // minuto, la columna de CPU se quedaria sin datos 5s cada 60 y
        // parpadearia. Las claves que desaparecieron si se pierden.
        const nh = {}
        for (let i = 0; i < units.length; i++) {
            const k = units[i].key
            nh[k] = (cpuHist[k] !== undefined) ? cpuHist[k] : []
        }
        cpuHist = nh
        requestMissingMeta()
        fastProc.running = true
    }

    function parseMeta(raw) {
        const lines = raw.split("\n")
        const copy = {}
        for (const k in meta) copy[k] = meta[k]
        for (let i = 0; i < lines.length; i++) {
            const ln = lines[i]
            if (ln.trim() === "") continue
            const idx = ln.indexOf("\t")
            if (idx < 0) continue
            const path = ln.substring(0, idx)
            const pkg = ln.substring(idx + 1).trim()
            if (path === "") continue
            copy[path] = pkg
        }
        meta = copy
    }

    function requestMissingMeta() {
        const files = []
        for (let i = 0; i < units.length; i++) {
            const u = units[i]
            const candidates = []
            if (u.fragmentPath && u.fragmentPath !== "") candidates.push(u.fragmentPath)
            if (u.execPath && u.execPath !== "" && u.execPath !== u.fragmentPath) candidates.push(u.execPath)
            for (let c = 0; c < candidates.length; c++) {
                const f = candidates[c]
                if (meta[f] !== undefined) continue
                let dup = false
                for (let j = 0; j < files.length; j++) {
                    if (files[j] === f) { dup = true; break }
                }
                if (!dup) files.push(f)
            }
        }
        if (files.length === 0) return
        metaProc.pending = files
        metaProc.running = true
    }

    Process {
        id: fastProc
        command: {
            const args = []
            for (let i = 0; i < root.units.length; i++) {
                const u = root.units[i]
                if (!u.controlGroup || u.controlGroup === "") continue
                args.push(u.key + "=" + u.controlGroup)
            }
            return ["bash", root.dir + "/qs-resources-fast.sh"].concat(args)
        }
        running: root.units.length > 0
        stdout: StdioCollector {
            id: fastOut
            waitForEnd: true
        }
        onExited: {
            const t = fastOut.data.toString()
            if (t && t.indexOf("###FAST") >= 0) root.parseFast(t)
        }
    }

    Process {
        id: gpuProc
        command: ["bash", root.dir + "/qs-services-gpu.sh"]
        stdout: StdioCollector {
            id: gpuOut
            waitForEnd: true
        }
        onExited: {
            const t = gpuOut.data.toString()
            if (t && t.indexOf("###GPU") >= 0) root.parseGpu(t)
        }
    }

    Process {
        id: slowProc
        command: ["bash", root.dir + "/qs-services-poll.sh"]
        running: true
        stdout: StdioCollector {
            id: slowOut
            waitForEnd: true
        }
        onExited: {
            const t = slowOut.data.toString()
            if (t && t.indexOf("###SYS") >= 0) root.parseSlow(t)
        }
    }

    Process {
        id: metaProc
        property var pending: []
        command: ["bash", root.dir + "/qs-services-meta.sh"].concat(pending)
        stdout: StdioCollector {
            id: metaOut
            waitForEnd: true
        }
        onExited: {
            const t = metaOut.data.toString()
            if (t) root.parseMeta(t)
        }
    }

    Process {
        id: bootProc
        command: ["bash", "-c", "systemctl list-dependencies --plain graphical.target --no-pager 2>/dev/null | awk '{print $1}'"]
        running: true
        stdout: StdioCollector {
            id: bootOut
            waitForEnd: true
        }
        onExited: {
            const t = bootOut.data.toString()
            if (t) root.parseBootChain(t)
        }
    }

    Process {
        id: nprocProc
        command: ["bash", "-c", "nproc"]
        stdout: StdioCollector {
            id: nprocOut
            waitForEnd: true
        }
        onExited: {
            const n = parseInt(nprocOut.data.toString().trim(), 10)
            if (n > 0) nproc = n
        }
    }

      Timer {
          // 1s: el carril rapido lee 3 archivos por unidad y sale en ~0.9ms,
          // medido.  Es 0.09% de un nucleo, asi que la cadencia la manda la
          // legibilidad del dato, no el costo.
          interval: 1000
          running: root.active
          repeat: true
          onTriggered: if (root.units.length > 0) fastProc.running = true
      }
  
    Process {
        id: netProc
        command: {
            // Solo la clave "s:nombre" o "u:nombre", sin el =controlGroup: el
            // script de red necesita el nombre, no el cgroup, y el mismo
            // filtro que descarta las u: esta adentro del script.
            const args = []
            for (let i = 0; i < root.units.length; i++) args.push(root.units[i].key)
            return ["bash", root.dir + "/qs-services-net.sh"].concat(args)
        }
        running: false
        stdout: StdioCollector {
            id: netOut
            waitForEnd: true
        }
        onExited: {
            const t = netOut.data.toString()
            if (t && t.indexOf("###NET") >= 0) root.parseNet(t)
        }
    }

      Timer {
          // 5s: qs-services-net.sh pide IPIngressBytes/IPEgressBytes de las 23
          // unidades de sistema por D-Bus y mide 41ms, o sea 0.8% de un nucleo a
          // esta cadencia. No puede ir a 1s como el carril rapido (seria 4%), y
          // bajarlo a 10s haria que una descarga se vea en escalones.
          interval: 5000
          running: root.active
          repeat: true
          onTriggered: if (root.units.length > 0) netProc.running = true
      }

      Timer {
          // 3s: nvidia-smi cuesta 59ms por llamada, asi que cada segundo seria
          // 6% de un nucleo y 3s queda en 2%. Antes era 8s y la tendencia del
          // detalle se veia en escalones muy grandes.
          interval: 3000
          running: root.active
          repeat: true
          onTriggered: gpuProc.running = true
      }
  
      Timer {
          // 60s: aca si van las propiedades caras por D-Bus (~110ms). Son
          // descripciones y rutas, que no cambian en un minuto.
          interval: 60000
          running: root.active
          repeat: true
          onTriggered: slowProc.running = true
      }
  
      // El widget escribe root.active al abrirse el panel. Con el panel cerrado
      // los tres timers quedan detenidos: no se lee ningun cgroup y no se lanza
      // ni un nvidia-smi, que es lo que de verdad cuesta. Lo que si corre una
      // sola vez al cargar la config son bootProc y slowProc (~200ms en total):
      // se dejan, para que la primera apertura ya muestre datos en vez de un
      // panel vacio durante un segundo.
      onActiveChanged: {
          if (!root.active) return
          bootProc.running = true
          nprocProc.running = true
          slowProc.running = true
          gpuProc.running = true
          root.tick++
      }
  }
