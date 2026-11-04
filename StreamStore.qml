pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Estado y acciones del widget Stream (Sunshine + Tailscale).
//
// Mismo contrato que ServiceStore: el store nace al cargar la config pero solo
// sondea con `active` en true (el widget lo escribe al abrir el popup), asi que
// con la hoja cerrada no corre ni un timer. La unica lectura que se hace sin
// popup es una sola al arrancar, para que el icono no arranque de mentira.
//
// Item y no QtObject: QtObject no tiene default property, y los Process y Timer
// de abajo tienen que poder declararse como hijos.
Item {
    id: root
    width: 0
    height: 0
    visible: false

    readonly property string dir: Quickshell.env("HOME") + "/.config/quickshell/scripts"

    // La unidad que controla este widget es la del paquete, no la sunshine.service
    // propia: la del paquete es la que se quedo con los puertos (47984/89/90 y
    // 47998-48010) y con la sesion. La unidad propia quedo como duplicado (dos
    // instancias escribiendo el mismo sunshine_state.json) y se dejo de usar.
    readonly property string sunshineUnit: "app-dev.lizardbyte.app.Sunshine.service"

    // Espejo del popup, igual que ServiceStore.active.
    property bool active: false

    // Ciclo en curso: el script ya corrio pero el estado real todavia no es el
    // esperado (sunshine tarda: ExecStartPre duerme 5s y despues engancha
    // wayland), asi que se sondea hasta cumplirse o hasta vencer el plazo.
    property bool busy: false
    property string pending: ""        // "on" | "off" | ""
    property bool confirming: false    // guardia armada, espera el segundo click

    property bool sunshineOn: false
    property bool tailscaleOn: false
    property bool streamActive: false  // transmision Moonlight en curso
    property bool peerActive: false    // par de la tailnet con trafico reciente
    property string tailIp: ""
    property string sunErr: ""
    property string tsErr: ""
    property string error: ""
    property int tick: 0

    readonly property bool on: sunshineOn && tailscaleOn

    // Algo te ata a la PC: o estas transmitiendo, o hay un equipo hablando por
    // la tailnet. En cualquiera de los dos casos desactivar deja afuera a
    // quien esta del otro lado, asi que hace falta confirmar.
    readonly property bool needsConfirm: streamActive || peerActive

    readonly property string statusLabel: {
        if (busy) return pending === "off" ? "Desactivando…" : "Activando…"
        if (error !== "") return error
        if (on) return "Activados"
        if (sunshineOn || tailscaleOn) return "A medias"
        return "Desactivados"
    }

    readonly property string confirmHint: {
        if (streamActive) return "Hay una transmisión en curso: te expulsa de Moonlight."
        if (peerActive) return "Hay un equipo usando la tailnet: si estás lejos, quedás sin acceso."
        return ""
    }

    function refresh() {
        statusProc.running = true
    }

    function toggle() {
        if (busy) return
        if (on) requestDisable(); else enable()
    }

    // La guardia: sin ella, un click desde Moonlight te mata la propia sesion.
    function requestDisable() {
        if (needsConfirm && !confirming) {
            confirming = true
            return
        }
        run("off")
    }

    function cancelConfirm() {
        confirming = false
        refresh()
    }

    function enable() {
        confirming = false
        run("on")
    }

    function run(v) {
        error = ""
        pending = v
        busy = true
        actProc.verb = v
        actProc.running = true
    }

    function parse(text) {
        const o = {}
        const lines = String(text).split("\n")
        for (var i = 0; i < lines.length; i++) {
            const l = lines[i]
            const eq = l.indexOf("=")
            if (eq > 0) o[l.substring(0, eq)] = l.substring(eq + 1).trim()
        }
        if (o.SUNSHINE !== undefined) sunshineOn = o.SUNSHINE === "active"
        if (o.TAILSCALE !== undefined) tailscaleOn = o.TAILSCALE === "up"
        if (o.STREAM !== undefined) streamActive = o.STREAM === "yes"
        if (o.PEER !== undefined) peerActive = o.PEER === "yes"
        if (o.TAILIP !== undefined) tailIp = o.TAILIP
        if (o.SUNSHINE_ERR !== undefined) sunErr = o.SUNSHINE_ERR
        if (o.TAILSCALE_ERR !== undefined) tsErr = o.TAILSCALE_ERR
        tick++
        settle()
    }

    // Resuelve la espera recien cuando el estado real es el pedido. Si sunshine
    // arranca pero tailscale no (o al reves), el plazo de abajo lo dice.
    function settle() {
        if (!busy) return
        const wantOn = pending === "on"
        const ok = wantOn ? (sunshineOn && tailscaleOn) : (!sunshineOn && !tailscaleOn)
        if (!ok) return
        busy = false
        pending = ""
        confirming = false
        settleTimer.stop()
        deadline.stop()
    }

    function failureText() {
        const fails = []
        if (pending === "on") {
            if (!sunshineOn) fails.push("Sunshine" + (sunErr !== "" ? " (" + sunErr + ")" : ""))
            if (!tailscaleOn) fails.push("Tailscale" + (tsErr !== "" ? " (" + tsErr + ")" : ""))
            return "No se activaron: " + fails.join(", ")
        }
        if (sunshineOn) fails.push("Sunshine sigue activo" + (sunErr !== "" ? " (" + sunErr + ")" : ""))
        if (tailscaleOn) fails.push("Tailscale sigue conectado" + (tsErr !== "" ? " (" + tsErr + ")" : ""))
        return "No se desactivaron: " + fails.join(", ")
    }

    onActiveChanged: {
        if (active) refresh()
        else confirming = false
    }

    Component.onCompleted: refresh()

    Process {
        id: statusProc
        command: ["bash", root.dir + "/qs-stream.sh", "status"]
        stdout: StdioCollector {
            id: statusOut
            waitForEnd: true
        }
        onExited: root.parse(statusOut.data.toString())
    }

    Process {
        id: actProc
        property string verb: "on"
        command: ["bash", root.dir + "/qs-stream.sh", verb]
        stdout: StdioCollector {
            id: actOut
            waitForEnd: true
        }
        onExited: {
            root.parse(actOut.data.toString())
            settleTimer.restart()
            deadline.restart()
        }
    }

    Timer {
        // 1s mientras dura el ciclo: sondea hasta que aparezca el estado pedido.
        id: settleTimer
        interval: 1000
        repeat: true
        running: root.busy
        onTriggered: root.refresh()
    }

    Timer {
        // 45s: un stop de sunshine puede tardar ~12s (SIGTERM + gracia de 10s
        // antes del kill de systemd) y un start unos 7s. Si a los 45 no se
        // cumple, se rinde y dice exactamente que fallo.
        id: deadline
        interval: 45000
        repeat: false
        onTriggered: {
            if (!root.busy) return
            root.error = root.failureText()
            root.busy = false
            root.pending = ""
            root.confirming = false
            root.refresh()
        }
    }

    Timer {
        // 5s solo con la hoja abierta: mantiene frescas las filas (IP, peer
        // activo, transmision en curso) mientras se mira el panel.
        interval: 5000
        repeat: true
        running: root.active && !root.busy
        onTriggered: root.refresh()
    }
}
