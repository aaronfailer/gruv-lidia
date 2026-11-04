import QtQuick
import Quickshell
import Quickshell.Io
import "."

Item {
    id: panel
    readonly property int panelWidth: 260
    width: panelWidth
    implicitHeight: mainColumn.implicitHeight + 28

    // quantum = el block size que el grafo esta usando ahora mismo
    // forzado = el que le imponemos con clock.force-quantum, 0 = auto
    // No siempre coinciden: con REAPER abierto via JACK el grafo se queda en
    // 128 y lo que force-quantum mueve es el periodo que negocia el driver.
    // Por eso el resaltado mira forzado y no quantum.
    property int quantum: 0
    property int forzado: -1
    property int salida: 0
    property int entrada: 0
    property real colchon: 0
    property real starvation: 0
    property string salud: ""
    property string estado: ""
    property bool aplicando: false

    // Lo inyecta LatencySheet desde el `open` del PopupShell. Es el unico gatillo
    // fiable para "el popup esta abierto": `visible` no sirve, porque esta hoja
    // vive dentro de una Window y en una Window la visibilidad no se propaga a
    // los items hijos, asi que `visible` esta en true tanto abierto como cerrado.
    property bool abierto: false

    readonly property string script:
        Quickshell.env("HOME") + "/.config/quickshell/scripts/lowlatency-quantum.sh"

    // "periodo" es lo que de verdad fija la latencia y el colchon del anillo.
    // Cada fila lleva SOLO su numero. El ms que se le ponia antes era el
    // periodo nominal, o sea un valor fijo de tabla: nunca cambiaba y no decia
    // nada del margen real, que es lo que sirve. El unico ms que se muestra es
    // el que mide la sonda, en la fila activa.
    property var valores: [
        { n: 0,    label: "Auto · PipeWire" },
        { n: 32 },
        { n: 64 },
        { n: 128 },
        { n: 256 },
        { n: 512 },
        { n: 1024 }
    ]

    function leer() {
        qReader.running = true
    }

    // Frames -> ms con coma decimal, a 48 kHz. Se usa solo si el periodo existe.
    function msDe(frames) {
        if (!frames || frames <= 0) return ""
        return (frames / 48).toFixed(2).replace(".", ",")
    }

    // La medicion va en su propia linea, no al lado del numero.
    //
    // La caja real son 208 px, NO los 260 del panel. La fila cuelga de
    // mainColumn, que ya descuenta 14 px de margen por lado, y el texto de la
    // segunda linea descuenta 18 a la izquierda (para alinear bajo el numero y
    // no bajo el bullet) y 6 a la derecha: 260 - 28 - 18 - 6 = 208.
    //
    // Medido con QFontMetricsF sobre FiraCode Nerd Font 9:
    //   s 1,33 · e 1,33 · colchón 5,3 ms        177,0 px   <- esto, con aire
    //   salida 1,33 · entrada 1,33 · col 5,3     199,1 px   entra, pero "col"
    //                                                      no dice que es
    //   salida 1,33 · entrada 1,33 · colchón 5,3 221,2 px   no cabe
    // Los nombres completos con "colchon" entero no entran en 208 px, asi que
    // van abreviados. El veredicto no se escribe: se lee del color, que para eso
    // esta colorSalud().
    function textoSalud() {
        if (panel.salud === "sin-audio") return "sin audio abierto"
        if (panel.salud === "sin-sonda") return "sonda no disponible"

        const out = panel.msDe(panel.salida)
        const inp = panel.msDe(panel.entrada)
        if (!out && !inp) return "sin audio abierto"

        const col = panel.colchon > 0 ? panel.colchon.toFixed(1).replace(".", ",") : "?"

        let periodos
        if (out && inp) periodos = "s " + out + " · e " + inp
        else if (out) periodos = "s " + out
        else periodos = "e " + inp

        return periodos + " · colchón " + col + " ms"
    }

    // sano = margen de sobra, borde = el hardware queda sin colchon para un
    // retraso del scheduler, riesgo = ya se perdio audio. El color se saca de
    // ahi, para no tener que leer la palabra.
    function colorSalud() {
        if (panel.salud === "riesgo") return Theme.accentRedBright
        if (panel.salud === "borde") return Theme.accentYellow
        if (panel.salud === "sano") return Theme.accent
        return Theme.textDim
    }

    // Las dos lecturas salen del mismo script: una devuelve stdout solo el
    // numero, asi que van en archivos separados en vez de mezclarse.
    Process {
        id: qReader
        command: ["bash", "-c", panel.script + " get > /tmp/qs_latency.txt 2>/dev/null; "
                                    + panel.script + " forzado > /tmp/qs_forced.txt 2>/dev/null; "
                                    + panel.script + " salida > /tmp/qs_out.txt 2>/dev/null; "
                                    + panel.script + " entrada > /tmp/qs_in.txt 2>/dev/null"]
        running: true
        onExited: {
            qFile.reload()
            forcedFile.reload()
            outFile.reload()
            inFile.reload()
        }
    }

    FileView {
        id: outFile
        path: "/tmp/qs_out.txt"
        onTextChanged: {
            const n = parseInt(outFile.text().trim(), 10)
            panel.salida = isNaN(n) ? 0 : n
        }
    }

    FileView {
        id: inFile
        path: "/tmp/qs_in.txt"
        onTextChanged: {
            const n = parseInt(inFile.text().trim(), 10)
            panel.entrada = isNaN(n) ? 0 : n
        }
    }

    // La sonda de colchon. A diferencia del qReader, esta SI cuesta: son dos
    // procesos Python con ventana de 0,3 s cada uno, o sea ~680 ms reales. Por
    // eso va aparte, con su propio Timer de 3 s atado a `abierto`.
    //
    // ANTES era un Process y se lanzaba con saludReader.running = true desde el
    // Timer. Eso solo dispara la PRIMERA vez: en cuanto el proceso termina,
    // Quickshell le devuelve running a false, y volver a asignarle true no lo
    // relanza. Por eso el colchon se quedaba congelado con el primer valor
    // medido y el usuario lo leia como dato estatico.
    //
    // execDetached es una llamada a funcion, no una maquina de estados: cada
    // llamada lanza uno y no queda nada que rearmar. Ademas no crea archivos
    // nuevos: escribe en el mismo /tmp/qs_salud.txt de siempre, sobrescrito.
    function sondear() {
        Quickshell.execDetached(["bash", "-c",
            panel.script + " salud > /tmp/qs_salud.txt 2>/dev/null"])
    }

    // execDetached no avisa cuando el comando acaba, asi que la recarga del
    // archivo va con un temporizador propio. 1,5 s es el margen real de la sonda
    // (~680 ms) con holgura. Recargar antes leeria el archivo viejo.
    Timer {
        id: saludReload
        interval: 1500
        repeat: false
        onTriggered: saludFile.reload()
    }

    FileView {
        id: saludFile
        path: "/tmp/qs_salud.txt"
        onTextChanged: {
            const text = saludFile.text().trim()
            if (!text) return
            // El script emite "clave=valor clave=valor ..." plano, para no
            // depender de que haya un parser de JSON en el path.
            //
            // salida/entrada NO se tocan aqui: ya los lee el qReader de 2 s, que
            // es mas barato y siempre activo. Esta sonda solo aporta lo que
            // medir el anillo, porque los periodos salen de hw_params.
            const kv = {}
            text.split(/\s+/).forEach((p) => {
                const i = p.indexOf("=")
                if (i > 0) kv[p.slice(0, i)] = p.slice(i + 1)
            })
            panel.colchon = parseFloat(kv.colchon) || 0
            panel.starvation = parseFloat(kv.starvation) || 0
            panel.salud = kv.estado || ""
        }
    }

    FileView {
        id: qFile
        path: "/tmp/qs_latency.txt"
        onTextChanged: {
            const text = qFile.text()
            if (!text || text.trim() === "") return
            const n = parseInt(text.trim(), 10)
            if (!isNaN(n) && n > 0) panel.quantum = n
        }
    }

    FileView {
        id: forcedFile
        path: "/tmp/qs_forced.txt"
        onTextChanged: {
            const text = forcedFile.text()
            if (!text || text.trim() === "") return
            const n = parseInt(text.trim(), 10)
            if (!isNaN(n) && n >= 0) panel.forzado = n
        }
    }

    FileView {
        id: statusFile
        path: "/tmp/qs_latency_status.txt"
        onTextChanged: {
            const text = statusFile.text()
            if (text && text.trim() !== "") panel.estado = text.trim()
        }
    }

    // El status file lo escribe el script. Se siembra una vez para que el primer
    // FileView no falle, y despues solo se relee cuando termina un set.
    Process {
        id: seedStatus
        command: ["bash", "-c", "[ -f /tmp/qs_latency_status.txt ] || echo listo > /tmp/qs_latency_status.txt"]
    }

    Component.onCompleted: {
        seedStatus.running = true
        statusFile.reload()
    }

    // Un solo Process para todos los clicks. n=0 llama a "auto", que devuelve
    // el control a PipeWire; el resto a "set <n>".
    Process {
        id: setter
        property string cmd: ""
        command: ["bash", "-c", panel.script + " " + setter.cmd
                            + " > /tmp/qs_latency.txt 2>/tmp/qs_latency_err.txt"]
        onExited: {
            panel.aplicando = false
            qFile.reload()
            forcedFile.reload()
            statusFile.reload()
        }
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: panel.leer()
    }

    // La sonda de colchon, cada 3 s y solo con el popup abierto. Va atada a
    // `abierto`, NO a `visible`: esta hoja cuelga de un PopupShell, que es una
    // Window, y en una Window la visibilidad no se propaga a los items hijos,
    // asi que `visible` da true tanto abierto como cerrado y la sonda nunca
    // estaria realmente apagada.
    //
    // Primero lee y despues mide, para que el panel ya tenga los periodos
    // cuando llega el veredicto. Un primer disparo al abrir, para no esperar
    // 3 s con la fila a medio llenar.
    Timer {
        interval: 3000
        running: panel.abierto
        repeat: true
        onTriggered: {
            panel.leer()
            panel.sondear()
            saludReload.restart()
        }
    }

    Connections {
        target: panel
        function onAbiertoChanged() {
            if (panel.abierto) {
                panel.leer()
                panel.sondear()
                saludReload.restart()
            }
        }
    }

    Column {
        id: mainColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 14
        spacing: 10

        Text {
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize11
            color: Theme.textMuted
            text: "Block size del audio"
        }

        Column {
            width: parent.width
            spacing: 4

            Repeater {
                model: panel.valores
                delegate: Item {
                    required property var modelData
                    width: parent.width
                    // La fila activa crece para que la medicion vaya en su
                    // propia linea. Con los dos textos en una sola linea se
                    // pisaban, y con el FiraCode monoespaciado no hay margen
                    // para la combinacion dentro de los 208 px reales.
                    height: activo ? 34 : 22
                    // Red de seguridad: sin esto cualquier desborde se dibuja
                    // encima de la fila de abajo en vez de cortarse.
                    clip: true

                    // Con forzado=0 la fila activa es "auto"; si hay valor
                    // forzado, es la que coincide con ese numero.
                    readonly property bool activo:
                        modelData.n === (panel.forzado > 0 ? panel.forzado : 0)

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.radius4
                        color: hover.containsMouse ? Theme.surfaceHover : "transparent"
                        border.color: activo ? Theme.accent : "transparent"
                        border.width: 1
                    }

                    Text {
                        id: minimal
                        anchors.top: parent.top
                        anchors.topMargin: activo ? 5 : 4
                        anchors.left: parent.left
                        anchors.leftMargin: 6
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize10
                        color: activo ? Theme.accent : Theme.textSecondary
                        elide: Text.ElideRight
                        // Solo el numero, en las dos filas. La fila activa antes
                        // ponia tambien "1,33 ms", que era el periodo nominal de
                        // tabla: con el driver en 64 frames coincidia con el "s"
                        // real de abajo y se leia duplicado, y si cambiaba el
                        // driver los dos numeros se contradecian. El unico ms
                        // que se muestra es el medido, en la linea de abajo.
                        text: (activo ? "● " : "○ ")
                              + (modelData.n === 0 ? modelData.label : modelData.n)
                    }

                    // Linea 2, solo en la fila activa: los periodos que negocia
                    // el driver y el colchon real del anillo. Las demas filas se
                    // quedan solo con su numero, porque un colchon inventado
                    // para un quantum que no esta puesto es peor que ninguno:
                    // el margen depende de la carga, no del numero de la tabla.
                    Text {
                        anchors.top: minimal.bottom
                        anchors.topMargin: 2
                        anchors.left: parent.left
                        // 18 = el ancho del bullet "● ", para que la medicion
                        // alinee bajo el numero y no bajo el borde.
                        anchors.leftMargin: 18
                        anchors.right: parent.right
                        anchors.rightMargin: 6
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize9
                        color: panel.colorSalud()
                        elide: Text.ElideRight
                        text: activo ? panel.textoSalud() : ""
                    }

                    MouseArea {
                        id: hover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (activo && !panel.aplicando) return
                            setter.cmd = modelData.n === 0 ? "auto" : "set " + modelData.n
                            panel.aplicando = true
                            panel.estado = modelData.n === 0 ? "volviendo a Auto · PipeWire..."
                                                         : "aplicando " + modelData.n + "..."
                            setter.running = true
                        }
                    }
                }
            }
        }

        Rectangle { width: parent.width; height: 1; color: Theme.surface }

        Text {
            width: parent.width
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize9
            color: panel.estado.startsWith("error") ? Theme.accentRedBright : Theme.textDim
            text: {
                // Aca va SOLO lo que no esta en la fila activa. Los periodos y
                // el colchon los muestra la fila, asi que repetirlos seria
                // mostrar lo mismo dos veces. Lo que queda de exclusividad es el
                // porcentaje de muestras sin datos, que no entra en la fila, y
                // el estado del force-quantum frente al quantum del grafo.
                const star = panel.starvation.toFixed(1).replace(".", ",")
                let extra = ""
                if (panel.salud && panel.salud !== "sin-audio" && panel.salud !== "sin-sonda") {
                    extra = " · " + star + "% sin datos"
                    // El veredicto en la fila va solo por color. Aca se escribe
                    // unicamente cuando NO es sano: si el estado es bueno no
                    // suma nada, y si es borde o riesgo el color solo no
                    // alcanza para saber que esta pasando.
                    if (panel.salud !== "sano") extra += " · " + panel.salud
                }

                if (panel.aplicando) return "aplicando en vivo, el audio no se corta"
                if (panel.estado.startsWith("error")) return panel.estado
                if (panel.forzado < 0) return "leyendo..." + extra
                if (panel.forzado === 0)
                    return "Auto · PipeWire negocia (grafo en " + panel.quantum + ")" + extra
                return "forzado a " + panel.forzado + " · el grafo sigue en " + panel.quantum
                       + (panel.quantum === panel.forzado ? "" : " (REAPER lo fija via JACK)")
                       + extra
            }
            wrapMode: Text.WordWrap
        }

        Text {
            width: parent.width
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize9
            color: Theme.textDim
            text: "Periodo real del driver, no el quantum pedido. Sin audio abierto no hay dato."
            wrapMode: Text.WordWrap
        }
    }
}
