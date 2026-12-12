import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import "."

// Icono Bluetooth de la barra izquierda.
//  - Si hay un dispositivo conectado muestra el glifo de ese dispositivo
//    (gamepad, telefono, auriculares...) en vez del glifo de Bluetooth.
//  - Debajo, y solo si el sistema reporta la bateria, un % chico.
//  - Sin conectados vuelve al glifo de Bluetooth con el color de siempre.
// Lectura reactiva de Quickshell.Bluetooth + UPower: sin subprocess ni /tmp.
//  - Al conectar un gamepad reafirma su lightbar (ver mas abajo).
//  - Si no hay nada por Bluetooth pero Sunshine creo el DualSense virtual
//    (mando emparejado a la TV), muestra ese mando via GamepadStore.
Item {
    id: root
    property bool bluetoothOpen: false
    readonly property bool btPowered: Bluetooth.defaultAdapter !== null
                                      && Bluetooth.defaultAdapter.enabled

    readonly property var primary: BluetoothUtil.primaryDevice()
    readonly property bool hasBt: primary !== null
    readonly property bool hasVirtual: !hasBt && GamepadStore.present
    readonly property int primaryBattery: hasBt ? BluetoothUtil.batteryFor(primary)
                                                 : (hasVirtual ? GamepadStore.battery : -1)
    readonly property bool showBattery: primaryBattery >= 0

    // --- Lightbar del gamepad ---------------------------------------------
    // Los clones DualShock 4 v2 pueden quedar con la luz blanca si otro
    // proceso le mando un output report sin color (p.ej. los reportes de
    // audio de padspeaker). El kernel guarda el azul del jugador 1 en
    // /sys/class/leds/<input>:red|green|blue, pero no lo reenvia solo, asi
    // que al detectar un gamepad conectado lo reafirmamos con
    // scripts/ds4-lightbar.py (no necesita root: el hidraw ya es del usuario).
    property var lightbarSeen: ({})
    property bool lightbarPending: false

    width: 30
    height: 30

    readonly property color glyphColor: root.bluetoothOpen ? Theme.iconWidgetOpen
                                       : ((root.btPowered || root.hasVirtual) ? Theme.iconWidget : Theme.textMuted)

    Text {
        x: Math.round((parent.width - width) / 2)
        // Con % debajo, el glifo sube y achica un poco para no encimarse
        // (sin % se queda exactamente como siempre: centrado, 16 px).
        y: root.showBattery ? 0 : Math.round((parent.height - height) / 2)
        font.family: Theme.fontFamily
        font.pixelSize: root.showBattery ? Theme.fontSize14 : Theme.fontSize16
        color: root.glyphColor
        text: root.hasBt ? BluetoothUtil.iconFor(root.primary.icon)
                         : (root.hasVirtual ? "\uF11B" : "\uF294")
    }

    Text {
        visible: root.showBattery
        x: Math.round((parent.width - width) / 2)
        y: parent.height - height - 1
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize8
        color: root.glyphColor
        text: root.primaryBattery + "%"
    }

    MouseArea {
        anchors.fill: parent
        anchors.margins: -6
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.bluetoothOpen = !root.bluetoothOpen
    }

    // Sondeo barato (sin subprocess): solo lanza el script cuando aparece un
    // gamepad conectado que antes no estaba, o al arrancar el shell.
    Timer {
        id: lightbarPoll
        interval: 3000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.syncLightbar()
    }

    // El mando tarda un instante en aceptar reportes despues del connect.
    Timer {
        id: lightbarDelay
        interval: 1500
        repeat: false
        onTriggered: lightbarProc.running = true
    }

    Process {
        id: lightbarProc
        command: [Quickshell.env("HOME") + "/.config/quickshell/scripts/ds4-lightbar.py",
                  "--tries", "3"]
        onExited: root.lightbarPending = false
    }

    function syncLightbar() {
        if (root.lightbarPending) return

        const vals = Bluetooth.devices.values
        const seen = {}
        let isNew = false
        for (let i = 0; i < vals.length; i++) {
            const d = vals[i]
            if (!d.connected || d.icon !== "input-gaming") continue
            seen[d.address] = true
            if (!root.lightbarSeen[d.address]) isNew = true
        }
        // Al desconectarse desaparece del set, asi que al reconectar se
        // vuelve a reafirmar el color.
        root.lightbarSeen = seen

        if (isNew) {
            root.lightbarPending = true
            lightbarDelay.restart()
        }
    }
}
