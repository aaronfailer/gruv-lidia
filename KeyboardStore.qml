pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

// Estado y backend del teclado en pantalla.
//
// El texto se inyecta con wtype: sube su propio keymap temporal, asi que no
// depende del layout del compositor para los niveles. El layout solo se usa
// para saber que leyenda tiene cada tecla (por ejemplo la N con virgulilla).
//
// Los atajos (Ctrl/Alt/Super + tecla) van por un teclado uinput real. wtype
// inventa sus propios keycodes (el primer keysym siempre es el keycode 1) y
// Hyprland resuelve los binds con el keymap del compositor: un SUPER+T de
// wtype llegaba como SUPER+Escape y no disparaba nada. Con uinput el
// compositor ve el keycode fisico y respeta todos los binds, incluidos
// ALT+Tab y SUPER+Ñ.
//
// Todos los modificadores son de un solo uso salvo Caps y la capa 123. Asi un
// clic en Shift y otro en una letra alcanza para una mayuscula, sin dejar el
// teclado "trabado" en un estado que despues haya que deshacer.
//
// Item y no QtObject: QtObject no tiene default property, asi que los Process,
// Timer y Connections de abajo no se podrian declarar como hijos directos
// (mismo criterio que ServiceStore/GamepadStore).
Item {
    id: root
    width: 0
    height: 0
    visible: false

    property string layout: "us"
    property string layoutName: ""
    property var keys: ({})
    property var compose: ({})
    property var deadText: ({})
    property bool ready: false
    property string loadError: ""

    property bool caps: false
    property bool shift: false
    property bool ctrl: false
    property bool alt: false
    property bool superKey: false
    property bool altGr: false
    property bool fn: false
    property bool symbols: false
    // Pagina del modo simbolos (0..KeyboardSymbols.pages.length-1). Se
    // mantiene mientras el modo siga activo para no perder la pagina elegida
    // al escribir varios simbolos seguidos.
    property int symbolPage: 0

    property string pendingDead: ""
    property string pendingLabel: ""

    // Cola de wtype. Process no encola: si se dispara `running` mientras ya
    // corre, el segundo comando se pierde. Con tecleo rapido eso se nota.
    property var jobQueue: []
    property bool writing: false

    // Teclado uinput para los atajos. El helper queda vivo y recibe una linea
    // por combinacion ("125 20" = SUPER+T). Si no se puede crear el
    // dispositivo, a los tres intentos se vuelve a wtype.
    property bool uinputReady: false
    property int uinputFailures: 0
    property var uinputQueue: []

    // El helper uinput solo vive mientras el teclado esta abierto: es un
    // python de ~22 MB que antes corria desde el boot sin que nadie lo usara.
    // KeyboardWidget lo activa al abrir/cerrar el popup.
    property bool active: false

    readonly property string scriptPath: Quickshell.shellPath("scripts/keyboard-layout.py")
    readonly property string uinputPath: Quickshell.shellPath("scripts/uinput-keys.py")

    readonly property var specialKeys: ({
        "escape": "Escape",
        "backspace": "BackSpace",
        "tab": "Tab",
        "enter": "Return",
        "left": "Left",
        "right": "Right",
        "up": "Up",
        "down": "Down",
        "home": "Home",
        "end": "End",
        "pageup": "Prior",
        "pagedown": "Next",
        "insert": "Insert",
        "delete": "Delete",
        "f1": "F1",
        "f2": "F2",
        "f3": "F3",
        "f4": "F4",
        "f5": "F5",
        "f6": "F6",
        "f7": "F7",
        "f8": "F8",
        "f9": "F9",
        "f10": "F10",
        "f11": "F11",
        "f12": "F12"
    })

    // Keycodes evdev de las teclas especiales, para los atajos con
    // modificador. Las letras y numeros ya llegan como keycode fisico a
    // pressCode(), asi que conservan el layout activo (por ejemplo SUPER+Ñ).
    readonly property var specialCodes: ({
        "escape": 1,
        "backspace": 14,
        "tab": 15,
        "enter": 28,
        "left": 105,
        "right": 106,
        "up": 103,
        "down": 108,
        "home": 102,
        "end": 107,
        "pageup": 104,
        "pagedown": 109,
        "insert": 110,
        "delete": 111,
        "f1": 59,
        "f2": 60,
        "f3": 61,
        "f4": 62,
        "f5": 63,
        "f6": 64,
        "f7": 65,
        "f8": 66,
        "f9": 67,
        "f10": 68,
        "f11": 87,
        "f12": 88
    })

    Component.onCompleted: reload()

    // ── Lectura del layout ──────────────────────────────────────

    function reload() {
        if (!layoutProcess.running && !reloadTimer.running)
            layoutProcess.running = true
    }

    Process {
        id: layoutProcess
        command: ["python3", root.scriptPath]
        stdout: StdioCollector {
            id: layoutOut
            waitForEnd: true
        }
        stderr: StdioCollector {
            id: layoutErr
            waitForEnd: true
        }
        onExited: function(exitCode, exitStatus) {
            if (exitCode !== 0) {
                const detail = layoutErr.text.trim()
                root.loadError = detail !== "" ? detail : "No se pudo leer el layout"
                root.ready = root.keys && Object.keys(root.keys).length > 0
                retryTimer.restart()
                return
            }
            try {
                const parsed = JSON.parse(layoutOut.text.trim())
                if (!parsed || !parsed.keys)
                    throw new Error("JSON de layout invalido")
                root.layout = parsed.layout || "us"
                root.layoutName = parsed.layoutName || root.layout
                root.keys = parsed.keys
                root.compose = parsed.compose || ({})
                root.deadText = parsed.deadText || ({})
                root.loadError = ""
                root.ready = true
            } catch (e) {
                root.loadError = String(e)
                retryTimer.restart()
            }
        }
    }

    Timer {
        id: retryTimer
        interval: 1500
        repeat: false
        onTriggered: root.reload()
    }

    // Hyprland avisa cuando se cambia de layout o se recarga la config. Se
    // vuelve a leer el layout real en vez de suponer que sigue igual.
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "activelayout" || event.name === "configreloaded") {
                reloadTimer.restart()
            }
        }
    }

    Timer {
        id: reloadTimer
        interval: 120
        repeat: false
        onTriggered: root.reload()
    }

    // ── Consultas de leyendas ──────────────────────────────────

    function entryFor(code) {
        return keys[String(code)] || null
    }

    function displayLevel() {
        if (altGr) return shift ? 3 : 2
        return shift ? 1 : 0
    }

    function setSymbolPage(index) {
        if (index < 0 || index >= KeyboardSymbols.pages.length) return
        symbolPage = index
    }

    function uppercaseLetter(text) {
        if (text.length !== 1) return text
        const upper = text.toUpperCase()
        const lower = text.toLowerCase()
        if (upper === lower || upper.length !== 1) return text
        return upper
    }

    function labelFor(code, level) {
        const entry = entryFor(code)
        if (!entry || !entry.labels) return ""
        let text = entry.labels[level] || ""
        if (text === "" && level !== 0) text = entry.labels[0] || ""
        if (level === 0) text = uppercaseLetter(text)
        return text
    }

    function deadFor(code, level) {
        const entry = entryFor(code)
        if (!entry || !entry.deads) return ""
        const dead = entry.deads[level] || ""
        return dead !== "" ? dead : (entry.deads[0] || "")
    }

    function symFor(code) {
        const entry = entryFor(code)
        return entry && entry.sym ? entry.sym : ""
    }

    // ── Estado de modificadores ─────────────────────────────────

    function toggleModifier(name) {
        if (name === "shift") shift = !shift
        else if (name === "ctrl") ctrl = !ctrl
        else if (name === "alt") alt = !alt
        else if (name === "super") superKey = !superKey
        else if (name === "altgr") altGr = !altGr
        else if (name === "caps") caps = !caps
        else if (name === "symbols") {
            symbols = !symbols
            fn = false
            // La tecla 123 siempre abre la primera pagina; las pestanas de
            // arriba saltan a otra sin tener que recorrerlas una por una.
            if (symbols) symbolPage = 0
        } else if (name === "fn") {
            fn = !fn
            // Fn y simbolos son capas excluyentes: Fn vuelve a las letras
            // para mostrar F1..F12 en la fila de numeros.
            if (fn) symbols = false
        }
    }

    function consumeOneShot() {
        shift = false
        ctrl = false
        alt = false
        superKey = false
        altGr = false
        fn = false
    }

    function clearPending() {
        pendingDead = ""
        pendingLabel = ""
    }

    // ── Activacion de teclas ────────────────────────────────────

    function action(name) {
        if (name === "shift" || name === "ctrl" || name === "alt"
                || name === "super" || name === "altgr"
                || name === "caps" || name === "symbols" || name === "fn") {
            // Los modificadores y las capas no cancelan una tilde pendiente:
            // asi se puede hacer ´ + Shift + A y obtener Á.
            toggleModifier(name)
            return
        }

        const sym = specialKeys[name]
        if (sym === undefined) return

        clearPending()
        if (ctrl || alt || superKey) {
            const code = specialCodes[name]
            if (code !== undefined && shortcutAvailable()) {
                injectShortcutCode(code)
            } else {
                injectShortcut(sym)
            }
        } else {
            const mods = []
            if (shift) mods.push("shift")
            injectKey(sym, mods)
        }
        consumeOneShot()
    }

    function pressCode(code) {
        const entry = entryFor(code)
        if (!entry) return

        // Ctrl/Alt/Super convierten la tecla en un atajo. Se manda el keycode
        // fisico por uinput para que Hyprland resuelva el bind con el layout
        // activo, igual que con el teclado real.
        if (ctrl || alt || superKey) {
            clearPending()
            if (shortcutAvailable()) {
                injectShortcutCode(code)
            } else {
                const sym = symFor(code)
                if (sym !== "" && sym.indexOf("dead_") !== 0)
                    injectShortcut(sym)
            }
            consumeOneShot()
            return
        }

        let level = displayLevel()
        let dead = entry.deads ? (entry.deads[level] || "") : ""
        let label = entry.labels ? (entry.labels[level] || "") : ""

        // Una tecla puede no tener leyenda en el nivel pedido (por ejemplo
        // espacio en nivel 1). Se usa el nivel base para no dejar la tecla
        // muerta.
        if (dead === "" && label === "" && level !== 0) {
            level = 0
            dead = entry.deads ? (entry.deads[0] || "") : ""
            label = entry.labels ? (entry.labels[0] || "") : ""
        }

        if (pendingDead !== "") {
            if (dead !== "") {
                // Otra tecla muerta reemplaza la anterior.
                pendingDead = dead
                pendingLabel = deadText[dead] || label || "◌"
                return
            }
            const baseText = applyCaps(label)
            const composed = compose[pendingDead + "|" + baseText]
            if (composed !== undefined) {
                injectText(composed)
            } else {
                const deadChar = deadText[pendingDead] || ""
                if (deadChar !== "") injectText(deadChar + baseText)
                else if (baseText !== "") injectText(baseText)
            }
            clearPending()
            consumeOneShot()
            return
        }

        if (dead !== "") {
            pendingDead = dead
            pendingLabel = deadText[dead] || label || "◌"
            consumeOneShot()
            return
        }

        if (label === "") {
            consumeOneShot()
            return
        }

        injectText(applyCaps(label))
        consumeOneShot()
    }

    // Simbolos y letras acentuadas de las paginas: no existen como teclas
    // fisicas en el layout, asi que se inyectan como texto. Se compone primero
    // (la tabla usa la letra base) y despues se aplica Shift/Caps, para que
    // ´ + e + Shift salga É y no se pierda la composicion.
    function pressText(text) {
        if (text === "") return
        let out = text
        if (pendingDead !== "") {
            const composed = compose[pendingDead + "|" + out]
            if (composed !== undefined) out = composed
            else out = (deadText[pendingDead] || "") + out
            clearPending()
        }
        if (shift || caps) {
            const upper = out.toUpperCase()
            if (upper.length === 1) out = upper
        }
        injectText(out)
        consumeOneShot()
    }

    function applyCaps(text) {
        if (!caps || text === "") return text
        let out = ""
        for (let i = 0; i < text.length; i++)
            out += swapCase(text.charAt(i))
        return out
    }

    function swapCase(ch) {
        const upper = ch.toUpperCase()
        const lower = ch.toLowerCase()
        if (upper === lower || upper.length !== 1) return ch
        return ch === upper ? lower : upper
    }

    // ── Backend uinput (atajos) ─────────────────────────────────

    function modifierCodes() {
        const codes = []
        if (ctrl) codes.push(29)       // KEY_LEFTCTRL
        if (alt) codes.push(56)        // KEY_LEFTALT
        if (superKey) codes.push(125)  // KEY_LEFTMETA
        if (shift) codes.push(42)      // KEY_LEFTSHIFT
        if (altGr) codes.push(100)     // KEY_RIGHTALT
        return codes
    }

    // Sin /dev/uinput (o sin python-evdev) el helper no arranca. A los tres
    // intentos se vuelve a wtype: los atajos dejan de disparar binds, pero
    // Ctrl+C/V y las teclas especiales siguen llegando a la app.
    function shortcutAvailable() {
        return uinputReady || uinputFailures < 3
    }

    function injectShortcutCode(code) {
        if (code === undefined || code <= 0) return
        const codes = modifierCodes()
        codes.push(code)
        const line = codes.join(" ") + "\n"
        if (uinputReady) {
            uinput.write(line)
            return
        }
        // El dispositivo tarda unas decimas en crearse; se guarda el atajo y
        // se manda apenas el helper avisa "ready".
        const next = uinputQueue.slice()
        next.push(line)
        uinputQueue = next
        // Setear uinput.running a mano romperia el binding `running:
        // root.active`; se activa el flag y el binding hace el resto.
        if (!root.active) root.active = true
    }

    function flushUinputQueue() {
        if (!uinputReady || uinputQueue.length === 0) return
        const pending = uinputQueue
        uinputQueue = []
        for (let i = 0; i < pending.length; i++)
            uinput.write(pending[i])
    }

    Process {
        id: uinput
        command: ["python3", root.uinputPath]
        stdinEnabled: true
        running: root.active
        stdout: SplitParser {
            onRead: function(data) {
                if (data.trim() !== "ready") return
                root.uinputFailures = 0
                root.uinputReady = true
                root.flushUinputQueue()
            }
        }
        onExited: function(exitCode, exitStatus) {
            root.uinputReady = false
            if (exitCode !== 0) {
                root.uinputFailures += 1
                if (root.uinputFailures >= 3)
                    console.warn("teclado en pantalla: uinput no disponible;"
                                 + " los atajos vuelven a wtype y no disparan binds")
            }
            if (root.uinputFailures < 3)
                uinputRestart.restart()
        }
    }

    Timer {
        id: uinputRestart
        interval: 2000
        repeat: false
        // root.active suele seguir en true: asignarlo otra vez no reinicia el
        // Process. exec() rearanca el helper con el mismo command, sin tocar
        // el binding `running: root.active` que KeyboardWidget controla.
        onTriggered: uinput.exec(["python3", root.uinputPath])
    }

    // ── Backend wtype ───────────────────────────────────────────

    function injectText(text) {
        if (text === "") return
        enqueue(["wtype", "--", text])
    }

    function injectKey(name, mods) {
        const args = ["wtype"]
        const pressed = mods || []
        for (let i = 0; i < pressed.length; i++)
            args.push("-M", pressed[i])
        args.push("-k", name)
        for (let i = pressed.length - 1; i >= 0; i--)
            args.push("-m", pressed[i])
        enqueue(args)
    }

    function injectShortcut(name) {
        const mods = []
        if (ctrl) mods.push("ctrl")
        if (alt) mods.push("alt")
        if (superKey) mods.push("logo")
        if (shift) mods.push("shift")
        injectKey(name, mods)
    }

    function enqueue(args) {
        const next = jobQueue.slice()
        next.push(args)
        jobQueue = next
        runNext()
    }

    function runNext() {
        if (writing || jobQueue.length === 0) return
        const next = jobQueue.slice()
        const job = next.shift()
        jobQueue = next
        writer.command = job
        writing = true
        writer.running = true
    }

    Process {
        id: writer
        onExited: function(exitCode, exitStatus) {
            root.writing = false
            root.runNext()
        }
    }
}
