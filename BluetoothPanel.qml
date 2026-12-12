import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import "."

// Panel Bluetooth sobre el modulo nativo Quickshell.Bluetooth.
//  - Lista, estado, icono y bateria: nativo (sin subprocess ni /tmp).
//  - Escaneo / encendido: propiedades escribibles del adaptador.
//  - Pareo: unico Process con bluetoothctl --agent NoInputNoOutput, porque el
//    modulo NO registra agente de pareo (ver src/bluetooth: sin RegisterAgent)
//    y BlueZ aborta con "Authentication attempt without agent".
Item {
    id: panel
    readonly property int panelWidth: 260
    readonly property int frameMargin: 14
    readonly property int maxPanelHeight: 560
    width: panelWidth
    implicitHeight: Math.min(maxPanelHeight, contentColumn.implicitHeight + 2 * frameMargin)
    height: implicitHeight

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool btPowered: adapter !== null && adapter.enabled

    // --- Lightbar del gamepad ---------------------------------------------
    // Presets que aplican el color al toque y lo recuerdan en un .conf; el
    // widget de la barra lo reafirma cada vez que se conecta el mando
    // (scripts/ds4-lightbar.py). Con la regla udev instalada el color tambien
    // queda en sysfs, asi que el rumble no lo revierte.
    readonly property string lightbarScript: Quickshell.env("HOME")
                                             + "/.config/quickshell/scripts/ds4-lightbar.py"
    readonly property string lightbarConf: Quickshell.env("HOME")
                                           + "/.config/quickshell/lightbar-color.conf"
    property string lightbarColor: "0,0,64"
    readonly property var lightbarPresets: [
        { rgb: "0,0,64",   css: "#0000ff", name: "Azul" },
        { rgb: "64,0,0",   css: "#ff0000", name: "Rojo" },
        { rgb: "0,64,0",   css: "#00ff00", name: "Verde" },
        { rgb: "32,0,32",  css: "#ff00ff", name: "Rosa" },
        { rgb: "64,64,64", css: "#ffffff", name: "Blanco" },
        { rgb: "0,0,0",    css: "#1a1a1a", name: "Apagado" }
    ]

    // Gamepad fisico por Bluetooth: es el unico caso en el que el color de la
    // luz tiene un camino real hasta el mando.
    readonly property bool hasPhysicalGamepad: {
        const vals = Bluetooth.devices.values
        for (let i = 0; i < vals.length; i++)
            if (vals[i].connected && vals[i].icon === "input-gaming")
                return true
        return false
    }

    function setLightbar(rgb) {
        panel.lightbarColor = rgb
        Quickshell.execDetached([panel.lightbarScript, "--rgb", rgb, "--save"])
    }

    // BlueZ confirma el escaneo por D-Bus de forma asincrona, asi que mientras
    // tanto el boton quedaria sin feedback. scanPending cubre ese hueco y
    // libera el boton si el escaneo nunca llega a arrancar.
    property bool scanPending: false
    readonly property bool scanning: panel.scanPending
                                     || (panel.adapter !== null && panel.adapter.discovering)

    property bool working: false
    property string lastStatus: ""

    // Operacion en curso, para poder terminarla desde las senales del dispositivo
    property var pendingDev: null
    property string pendingKind: ""   // connect | disconnect | forget | pair
    property bool connectArmed: false

    function setStatus(msg) { panel.lastStatus = msg }

    function finish(msg) {
        panel.working = false
        panel.pendingKind = ""
        panel.connectArmed = false
        panel.pendingDev = null
        panel.setStatus(msg)
    }

    function findDevice(addr) {
        const vals = Bluetooth.devices.values
        for (let i = 0; i < vals.length; i++)
            if (vals[i].address === addr) return vals[i]
        return null
    }

    // Icono por tipo de dispositivo: el mapa vive en BluetoothUtil (compartido
    // con el icono de la barra) para no tener dos copias que se desincronicen.
    function iconFor(ic) { return BluetoothUtil.iconFor(ic) }

    function devName(d) {
        return d.name || d.deviceName || d.address
    }

    function battText(d) {
        const pct = BluetoothUtil.batteryFor(d)
        return pct >= 0 ? pct + "%" : ""
    }

    function togglePower() {
        if (!panel.adapter) return
        panel.adapter.enabled = !panel.adapter.enabled
        if (panel.adapter.enabled) panel.setStatus("Bluetooth encendido")
        else panel.setStatus("Bluetooth apagado")
    }

    function toggleScan() {
        if (!panel.adapter || !panel.btPowered || panel.scanPending) return

        if (panel.adapter.discovering) {
            panel.scanPending = false
            panel.adapter.discovering = false
            return
        }

        panel.setStatus("Busca el dispositivo en modo pareo")
        panel.adapter.pairable = true
        panel.scanPending = true
        panel.adapter.discovering = true
    }

    function actOn(dev) {
        if (panel.working || !dev) return

        if (dev.connected) {
            panel.working = true
            panel.pendingDev = dev
            panel.pendingKind = "disconnect"
            panel.setStatus("Desconectando...")
            dev.disconnect()
            return
        }

        if (!dev.bonded) {
            // Pareo: unico punto que sigue usando bluetoothctl (sin agente nativo)
            if (panel.adapter) panel.adapter.pairable = true
            panel.working = true
            panel.pendingDev = dev
            panel.pendingKind = "pair"
            panel.setStatus("Emparejando... mantené Share + PS hasta que la luz parpadee")
            pairProcess.deviceAddress = dev.address
            pairProcess.running = true
            return
        }

        panel.working = true
        panel.pendingDev = dev
        panel.pendingKind = "connect"
        panel.connectArmed = false
        panel.setStatus("Conectando...")
        if (!dev.trusted) dev.trusted = true
        dev.connect()
        panel.connectArmed = true
    }

    function forgetDev(dev) {
        if (panel.working || !dev || !dev.bonded) return
        panel.working = true
        panel.pendingDev = dev
        panel.pendingKind = "forget"
        panel.setStatus("Olvidando dispositivo...")
        dev.forget()
    }

    // Senales del dispositivo en curso: completan (o dejan fallar) la operacion.
    Connections {
        target: panel.pendingDev
        enabled: panel.pendingDev !== null

        function onStateChanged() {
            const d = panel.pendingDev
            if (!d || panel.pendingKind === "") return
            if (panel.pendingKind === "connect") {
                if (d.state === BluetoothDeviceState.Connected)
                    panel.finish("Conectado")
                else if (d.state === BluetoothDeviceState.Disconnected && panel.connectArmed)
                    panel.finish("No se pudo conectar")
            } else if (panel.pendingKind === "disconnect") {
                if (d.state === BluetoothDeviceState.Disconnected)
                    panel.finish("Desconectado")
            }
        }

        function onConnectedChanged() {
            const d = panel.pendingDev
            if (!d || panel.pendingKind === "") return
            if (panel.pendingKind === "connect" && d.connected)
                panel.finish("Conectado")
            else if (panel.pendingKind === "disconnect" && !d.connected)
                panel.finish("Desconectado")
        }

        function onBondedChanged() {
            const d = panel.pendingDev
            if (!d || panel.pendingKind !== "forget") return
            if (!d.bonded) panel.finish("Dispositivo olvidado")
        }
    }

    // Red de seguridad: si la D-Bus no contesta, no deja la UI trabada.
    Timer {
        id: watchdog
        interval: 8000
        running: panel.working && panel.pendingKind !== "" && panel.pendingKind !== "pair"
        onTriggered: {
            if (!panel.working) return
            const d = panel.pendingDev
            if (panel.pendingKind === "connect")
                panel.finish(d && d.connected ? "Conectado" : "No se pudo conectar")
            else if (panel.pendingKind === "disconnect")
                panel.finish(d && !d.connected ? "Desconectado" : "No se pudo desconectar")
            else if (panel.pendingKind === "forget")
                panel.finish(d && !d.bonded ? "Dispositivo olvidado" : "No se pudo olvidar")
        }
    }

    // Unico subprocess restante: pareo con agente (el modulo no registra agente).
    Process {
        id: pairProcess
        property string deviceAddress: ""
        // La sesion CLI tambien activa este agente como predeterminado antes de pedir el pareo.
        // El pipe cierra stdin al terminar, asi bluetoothctl sale al completar la operacion.
        command: ["bash", "-c", "printf 'default-agent\npair %s\n' \"$1\" | bluetoothctl --timeout 45 --agent NoInputNoOutput", "bluetoothctl", deviceAddress]
        stdout: StdioCollector { id: pairOut; waitForEnd: true }
        stderr: StdioCollector { id: pairErr; waitForEnd: true }
        onExited: (exitCode) => {
            const raw = pairErr.data.toString() || pairOut.data.toString()
            // bluetoothctl puede salir 0 aunque el pareo haya fallado.
            if (exitCode === 0 && /Pairing successful|Paired/i.test(raw)) {
                const dev = panel.findDevice(pairProcess.deviceAddress)
                if (!dev) { panel.finish("Pareado OK"); return }
                dev.trusted = true
                panel.setStatus("Pareado, conectando...")
                panel.working = true
                panel.pendingDev = dev
                panel.pendingKind = "connect"
                panel.connectArmed = false
                dev.connect()
                panel.connectArmed = true
            } else {
                const raw = pairErr.data.toString() || pairOut.data.toString()
                panel.finish("Fallo el pareo: " + panel.shortErr(raw))
            }
        }
    }

    // Deja "org.bluez.Error.NotAvailable" -> "NotAvailable" para que entre en el panel
    function shortErr(out) {
        if (!out) return "sin detalle"
        if (/AuthenticationCanceled|AuthenticationRejected|AuthenticationTimeout/i.test(out))
            return "Mantené Share + PS hasta que la luz parpadee"
        let last = out.split("\n").filter(function(l){ return l.trim() !== "" }).pop() || out
        last = last.replace(/^.*org\.bluez\./, "")
        last = last.replace(/^Fallo|^Failed|^error:/i, "").trim()
        return last.length > 34 ? last.slice(0, 34) : (last || out.slice(0, 34))
    }

    // El escaneo nativo no se detiene solo: lo cortamos a los 30 s.
    Timer {
        interval: 30000
        running: panel.scanning
        onTriggered: if (panel.adapter) panel.adapter.discovering = false
    }

    // Cuando BlueZ confirma, el feedback lo da el propio adaptador.
    Connections {
        target: panel.adapter
        function onDiscoveringChanged() {
            if (panel.adapter && panel.adapter.discovering) panel.scanPending = false
        }
    }

    // Si la puesta en marcha no llega a confirmarse, se libera el boton.
    Timer {
        interval: 4000
        running: panel.scanPending && !(panel.adapter !== null && panel.adapter.discovering)
        onTriggered: panel.scanPending = false
    }

    onScanningChanged: {
        if (scanning) return
        panel.scanPending = false
        // Cerrar tambien el modo pareo: antes quedaba pairable=true para
        // siempre al terminar el escaneo (manual o por timeout de 30 s).
        if (panel.adapter) panel.adapter.pairable = false
        if (panel.lastStatus === "Busca el dispositivo en modo pareo")
            panel.setStatus("")
    }

    // Color recordado en disco: marca el preset activo, incluso tras
    // reiniciar el shell (el script lo reescribe al elegir un color).
    FileView {
        id: lightbarConfFile
        path: panel.lightbarConf
        watchChanges: true
        onTextChanged: {
            const t = lightbarConfFile.text().trim()
            if (/^\d{1,3},\d{1,3},\d{1,3}$/.test(t)) panel.lightbarColor = t
        }
    }

    // --- Salida de audio del mando (auriculares / parlante) ----------
    readonly property string padspeakerRoute: Quickshell.env("XDG_RUNTIME_DIR")
                                              + "/padspeaker/route.json"
    readonly property string padspeakerBin: Quickshell.env("HOME")
                             + "/.venvs/padspeaker/bin/padspeaker"
    property string outputMode: "headphones"
    property string outputStatus: ""

    function findGamepad() {
        const vals = Bluetooth.devices.values
        for (let i = 0; i < vals.length; i++)
            if (vals[i].connected && vals[i].icon === "input-gaming")
                return vals[i]
        return null
    }

    function setOutputMode(mode) {
        const dev = findGamepad()
        if (!dev) {
            panel.outputStatus = "Mando no encontrado por Bluetooth"
            return
        }
        panel.outputMode = mode
        panel.outputStatus = "Aplicando " + (mode === "headphones" ? "auriculares" : "parlante") + "..."
        Quickshell.execDetached([panel.padspeakerBin, "output", dev.address, mode])
    }

    // Lee route.json al cargar para reflejar el modo activo sin esperar a un cambio.
    Component.onCompleted: {
        routeFile.reload()
    }

    FileView {
        id: routeFile
        path: panel.padspeakerRoute
        watchChanges: true
        onTextChanged: {
            const t = routeFile.text().trim()
            if (!t) return
            try {
                const o = JSON.parse(t)
                if (o.output === "speaker" || o.output === "headphones") {
                    panel.outputMode = o.output
                    // La ruta ya se aplicó: quitar el "Aplicando..." para no
                    // dejar un estado viejo colgado en el widget.
                    if (panel.outputStatus.startsWith("Aplicando"))
                        panel.outputStatus = ""
                }
            } catch (e) {
                panel.outputStatus = "No se pudo leer route.json"
            }
        }
    }

    Flickable {
        anchors.fill: parent
        anchors.margins: panel.frameMargin
        contentHeight: contentColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: contentColumn
            width: parent.width
            spacing: 10

            Text {
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize11
                color: Theme.textMuted
                text: "\uF093 Bluetooth"
            }

            Row {
                width: parent.width
                spacing: 8
                Rectangle {
                    width: 44; height: 22; radius: 11
                    color: panel.btPowered ? Theme.accentBlue : Theme.surface
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.togglePower()
                        Rectangle {
                            x: panel.btPowered ? parent.width - width : 0
                            y: (parent.height - height) / 2
                            width: 18; height: 18; radius: 9
                            color: Theme.textPrimary
                            Behavior on x { NumberAnimation { duration: 150 } }
                        }
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize12
                    color: panel.btPowered ? Theme.textPrimary : Theme.textMuted
                    text: panel.btPowered ? "Encendido" : "Apagado"
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.surface }

            Rectangle {
                width: parent.width; height: 28; radius: Theme.radius4
                color: scanBtnHover.containsMouse ? Theme.surfaceHover : "transparent"
                border.color: Theme.border; border.width: 1
                opacity: panel.btPowered ? 1.0 : Theme.opacityDisabled
                Text {
                    anchors.centerIn: parent
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize11
                    color: panel.scanning ? Theme.textSecondary : Theme.textPrimary
                    text: panel.scanning ? "Escaneando..." : "Escanea dispositivos"
                }
                MouseArea {
                    id: scanBtnHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: panel.toggleScan()
                }
            }

            // Estado / errores visibles: antes iban todos a /dev/null
            Text {
                visible: panel.lastStatus !== ""
                width: parent.width
                wrapMode: Text.WordWrap
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize10
                color: panel.working ? Theme.accentBlue : Theme.textMuted
                text: panel.lastStatus
            }

            Column {
                width: parent.width
                spacing: 6

                Text {
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize11
                    color: Theme.textMuted
                    text: "Salida de audio del mando"
                }

                Row {
                    width: parent.width
                    spacing: 4
                    Repeater {
                        model: [
                            { mode: "headphones", label: "Auriculares", icon: "\uF025" },
                            { mode: "speaker",    label: "Parlante",    icon: "\uF028" }
                        ]
                        delegate: Rectangle {
                            id: outputBtn
                            required property var modelData
                            readonly property bool selected: panel.outputMode === modelData.mode
                            width: (parent.width - parent.spacing) / 2
                            height: 30
                            radius: Theme.radius4
                            color: selected ? Theme.accent
                                            : (outputHover.hovered ? Theme.surfaceHover : Theme.surface)
                            border.color: selected ? Theme.accent : Theme.border
                            border.width: 1
                            Behavior on color { ColorAnimation { duration: 120 } }

                            HoverHandler { id: outputHover }

                            Text {
                                anchors.centerIn: parent
                                width: parent.width - 8
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize9
                                color: outputBtn.selected ? Theme.background : Theme.textSecondary
                                text: modelData.icon + " " + modelData.label
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: panel.setOutputMode(modelData.mode)
                            }
                        }
                    }
                }

                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize9
                    color: Theme.textMuted
                    text: panel.outputStatus
                    visible: panel.outputStatus !== ""
                }

                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize9
                    color: Theme.textMuted
                    text: "Auriculares silencia el parlante integrado (anti-fase); Parlante usa el audio normal."
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.surface }

            Text {
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize11
                color: Theme.textMuted
                text: "Dispositivos"
            }

            Column {
                width: parent.width
                spacing: 4

                Repeater {
                    model: Bluetooth.devices

                    delegate: Item {
                        id: row
                        required property var modelData
                        width: parent.width
                        height: 24

                        readonly property bool isConnected: modelData.connected
                        readonly property bool isBonded: modelData.bonded

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.radius4
                            color: rowHover.hovered ? Theme.surfaceHover : "transparent"
                        }

                        HoverHandler { id: rowHover }

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize11
                            color: row.isConnected ? Theme.accent
                                 : (row.isBonded ? Theme.textSecondary : Theme.textMuted)
                            text: panel.iconFor(modelData.icon)
                        }

                        // Acciones a la derecha: [bateria] [accion] [olvidar]
                        Row {
                            id: rightSide
                            anchors.right: parent.right
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 3

                            Text {
                                visible: panel.battText(modelData) !== ""
                                anchors.verticalCenter: parent.verticalCenter
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize9
                                color: Theme.textSecondary
                                text: panel.battText(modelData)
                            }

                            Rectangle {
                                width: 50; height: 18; radius: 3
                                color: "transparent"
                                border.color: row.isConnected ? Theme.accentRed
                                           : (row.isBonded ? Theme.accentBlue : Theme.accent)
                                border.width: 1
                                opacity: panel.working ? 0.5 : 1.0
                                Text {
                                    anchors.centerIn: parent
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSize9
                                    color: row.isConnected ? Theme.accentRedBright
                                         : (row.isBonded ? Theme.accentBlueBright : Theme.accent)
                                    // Sin parear -> "Parear" (decia Conectar y fallaba siempre)
                                    text: row.isConnected ? "Descon."
                                         : (row.isBonded ? "Conectar" : "Parear")
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: panel.actOn(modelData)
                                }
                            }

                            Rectangle {
                                visible: row.isBonded
                                width: 16; height: 18; radius: 3
                                color: forgetHover.containsMouse ? Theme.surface : "transparent"
                                border.color: Theme.border
                                border.width: 1
                                opacity: panel.working ? 0.5 : 1.0
                                Text {
                                    anchors.centerIn: parent
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSize9
                                    color: Theme.textMuted
                                    text: "\u2715"
                                }
                                MouseArea {
                                    id: forgetHover
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: panel.forgetDev(modelData)
                                }
                            }
                        }

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 26
                            anchors.right: rightSide.left
                            anchors.rightMargin: 4
                            anchors.verticalCenter: parent.verticalCenter
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize10
                            color: row.isConnected ? Theme.accent
                                 : (row.isBonded ? Theme.textSecondary : Theme.textMuted)
                            text: panel.devName(modelData)
                        }
                    }
                }

                Text {
                    visible: Bluetooth.devices.values.length === 0
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize10
                    color: Theme.border
                    text: "No hay dispositivos"
                }
            }

            // --- Luz del mando -------------------------------------------
            // Solo para el DS4 fisico conectado a la PC: con el mando en la TV
            // el color no tiene por donde llegar (el cliente Moonlight de la TV
            // no anuncia LI_CCAP_RGB_LED: su arrival packet llega con
            // capabilities 0x0001, sin RGB).
            Rectangle {
                visible: panel.hasPhysicalGamepad
                width: parent.width; height: 1; color: Theme.surface
            }

            Column {
                visible: panel.hasPhysicalGamepad
                width: parent.width
                spacing: 6

                Text {
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize11
                    color: Theme.textMuted
                    text: "Luz del mando"
                }

                Row {
                    spacing: 10

                    Repeater {
                        model: panel.lightbarPresets

                        delegate: Item {
                            required property var modelData
                            width: 22; height: 22

                            Rectangle {
                                anchors.fill: parent
                                radius: width / 2
                                color: modelData.css
                                border.width: panel.lightbarColor === modelData.rgb ? 2 : 1
                                border.color: panel.lightbarColor === modelData.rgb
                                              ? Theme.textPrimary : Theme.border
                            }

                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: panel.setLightbar(modelData.rgb)
                            }
                        }
                    }
                }

                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize9
                    color: Theme.textMuted
                    text: "Se guarda y se reaplica al conectar el mando"
                }
            }

            // Mando virtual de Sunshine: existe mientras hay stream, pero el
            // cliente de la TV no manda bateria ni acepta color.
            Column {
                visible: GamepadStore.present && !panel.hasPhysicalGamepad
                width: parent.width
                spacing: 4

                Rectangle {
                    width: parent.width; height: 1; color: Theme.surface
                }

                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize9
                    color: Theme.textMuted
                    text: "Mando virtual de Sunshine: sin batería ni luz (la TV no las reenvía)"
                }
            }
        }
    }
}
