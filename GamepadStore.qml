pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Estado de los gamepads PlayStation que NO pasan por Bluetooth.
//
// Item y no QtObject: QtObject no tiene default property, asi que los Process
// y Timer de abajo no se podrian declarar como hijos (mismo criterio que
// ServiceStore/StreamStore).
//
// Para que existe:
//   Con el mando emparejado a la TV, Sunshine crea un DualSense virtual por
//   uhid (libvirtualhid) al abrir la sesion. Ese mando no aparece en
//   Quickshell.Bluetooth porque no es Bluetooth, pero si en sysfs y UPower, y
//   el panel necesita saber que hay un mando para ofrecer la luz.
//
// Bateria:
//   libvirtualhid escribe full/100% en el reporte cuando el cliente no manda
//   eventos de bateria (Moonlight TV no los manda; Moonlight Android solo en
//   Android 12+ y si InputDevice.getBatteryState() esta presente). Ese
//   100%/Full es el valor por defecto, no una medicion, asi que se muestra el
//   % recien cuando el numero cambia al menos una vez en la sesion.
//
// Sondeo cada 5s con un sh minimo: son cuatro lecturas de sysfs, y no hay en
// Quickshell 0.3 un watcher de directorios que evite el poll.
Item {
    id: root
    width: 0
    height: 0
    visible: false

    readonly property string dir: Quickshell.env("HOME") + "/.config/quickshell/scripts"

    property bool phys: false        // DS4 fisico conectado a la PC
    property bool present: false     // DS5 virtual de Sunshine (streaming)
    property int battery: -1         // % real; -1 = sin dato
    property string led: ""          // "r,g,b" del LED del virtual
    property bool batteryReal: false // ya se vio un valor distinto del default

    // Default de libvirtualhid: 100% cuando no llego ningun evento. El status
    // puede ser "Full" o "Discharging", asi que solo la capacidad lo delata.
    function isPlaceholder(cap, status) {
        return cap === "100"
    }

    function parse(text) {
        const o = {}
        const lines = String(text).split("\n")
        for (let i = 0; i < lines.length; i++) {
            const l = lines[i]
            const eq = l.indexOf("=")
            if (eq > 0) o[l.substring(0, eq)] = l.substring(eq + 1).trim()
        }

        phys = o.PHYS === "1"
        led = o.VIRT_LED || ""

        const nowPresent = o.VIRT === "1"
        if (!nowPresent) {
            // Al cortar el stream desaparece el mando: la proxima sesion
            // arranca de nuevo sin dato real.
            batteryReal = false
            present = false
            battery = -1
            return
        }

        present = true
        const cap = o.VIRT_CAP || ""
        const status = o.VIRT_STATUS || ""
        if (!isPlaceholder(cap, status)) batteryReal = true
        const n = parseInt(cap, 10)
        battery = (batteryReal && !isNaN(n)) ? n : -1
    }

    function refresh() {
        if (statusProc.running) return
        statusProc.running = true
    }

    Component.onCompleted: refresh()

    Timer {
        interval: 5000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Process {
        id: statusProc
        command: ["sh", root.dir + "/gamepad-status.sh"]
        stdout: StdioCollector {
            id: statusOut
            waitForEnd: true
        }
        onExited: root.parse(statusOut.data.toString())
    }
}
