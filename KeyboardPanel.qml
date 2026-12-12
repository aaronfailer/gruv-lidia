import QtQuick
import "."

// Panel del teclado: 5 filas de 15 unidades.
//
// La grilla usa los mismos evdev que un teclado ISO/ANSI comun. Las leyendas
// salen de KeyboardStore (layout real de Hyprland), no estan hardcodeadas, asi
// que en es aparece la N con virgulilla y en otro layout aparecen sus teclas.
Item {
    id: panel

    // Escala que llega desde la hoja. Todas las medidas derivan de aca para
    // que el teclado crezca o se achique completo y el texto siga nitido.
    property real scaleFactor: 1.0

    readonly property real sf: Math.max(0.5, Math.min(2.2, scaleFactor))
    readonly property int unit: Math.round(40 * sf)
    readonly property int keyGap: Math.max(1, Math.round(3 * sf))
    readonly property int rowHeight: Math.round(50 * sf)
    readonly property int innerWidth: unit * 15 + keyGap * 14
    readonly property int rowsTop: Math.round(35 * sf)
    readonly property int panelWidth: Math.round(680 * sf)
    readonly property int panelHeight: Math.round(334 * sf)

    // Franja de estado (arriba de la grilla). El margen izquierdo extra deja
    // libre el circulo de arrastre de la esquina superior izquierda.
    readonly property int statusTop: Math.round(9 * sf)
    readonly property int statusLeftMargin: Math.round(22 * sf)
    readonly property int statusFontSize: Math.max(6, Math.round(10 * sf))
    readonly property int separatorTop: Math.round(29 * sf)
    readonly property int statusRightWidth: Math.round(260 * sf)
    readonly property int statusWidth: Math.max(0, Math.round(360 * sf) - statusLeftMargin)

    width: panelWidth
    implicitHeight: panelHeight

    // evdev 41 = º/ª (a la izquierda del 1 en es), 2..11 = 1..0,
    // 12 = '/?, 13 = ¡/¿, y Backspace de 2 unidades al final.
    readonly property var row0: [
        { code: 41 },
        { code: 2 }, { code: 3 }, { code: 4 }, { code: 5 },
        { code: 6 }, { code: 7 }, { code: 8 }, { code: 9 },
        { code: 10 }, { code: 11 },
        { code: 12 }, { code: 13 },
        { action: "backspace", label: "⌫", units: 2 }
    ]

    // Tab, Q..P, `^, +*, y un segundo Backspace al final (comodo con mouse).
    readonly property var row1: [
        { action: "tab", label: "Tab", units: 1.5 },
        { code: 16 }, { code: 17 }, { code: 18 }, { code: 19 },
        { code: 20 }, { code: 21 }, { code: 22 }, { code: 23 },
        { code: 24 }, { code: 25 },
        { code: 26 }, { code: 27 },
        { action: "backspace", label: "⌫", units: 1.5 }
    ]

    // Caps, A..L, Ñ, ´, Enter.
    readonly property var row2: [
        { action: "caps", label: "Caps", units: 1.75 },
        { code: 30 }, { code: 31 }, { code: 32 }, { code: 33 },
        { code: 34 }, { code: 35 }, { code: 36 }, { code: 37 },
        { code: 38 }, { code: 39 }, { code: 40 },
        { action: "enter", label: "Enter", units: 2.25 }
    ]

    // Shift, ç, Z..M, , . -, Shift.
    readonly property var row3: [
        { action: "shift", label: "Shift", units: 1.25 },
        { code: 43 },
        { code: 44 }, { code: 45 }, { code: 46 }, { code: 47 },
        { code: 48 }, { code: 49 }, { code: 50 }, { code: 51 },
        { code: 52 }, { code: 53 },
        { action: "shift", label: "Shift", units: 2.75 }
    ]

    // Esc, Ctrl, Super, Alt, espacio, AltGr, 123, Fn, flechas.
    readonly property var row4: [
        { action: "escape", label: "Esc" },
        { action: "ctrl", label: "Ctrl" },
        { action: "super", label: "Super" },
        { action: "alt", label: "Alt" },
        { code: 57, units: 5 },
        { action: "altgr", label: "AltGr" },
        { action: "symbols", label: "123" },
        { action: "fn", label: "Fn" },
        { action: "left", label: "←", units: 0.75 },
        { action: "up", label: "↑", units: 0.75 },
        { action: "down", label: "↓", units: 0.75 },
        { action: "right", label: "→", units: 0.75 }
    ]

    // Capa Fn: la fila de numeros pasa a F1..F12 + Ins + Del. Tiene que tener
    // la misma cantidad de teclas que row0 (14) porque keyFor mapea por
    // indice; el ancho total se conserva dando a Del las 2 unidades que tenia
    // Backspace. Esc no se repite aca: ya esta en la fila de abajo.
    readonly property var fnRow0: [
        { action: "f1", label: "F1" },
        { action: "f2", label: "F2" },
        { action: "f3", label: "F3" },
        { action: "f4", label: "F4" },
        { action: "f5", label: "F5" },
        { action: "f6", label: "F6" },
        { action: "f7", label: "F7" },
        { action: "f8", label: "F8" },
        { action: "f9", label: "F9" },
        { action: "f10", label: "F10" },
        { action: "f11", label: "F11" },
        { action: "f12", label: "F12" },
        { action: "insert", label: "Ins" },
        { action: "delete", label: "Delete", units: 2 }
    ]

    // Filas que se muestran ahora. En modo simbolos las cuatro primeras filas
    // salen de la pagina activa (15 teclas cada una) y la fila de abajo sigue
    // siendo la de modificadores. En modo letras, Fn cambia solo la fila de
    // numeros por F1..F12.
    readonly property var activeRows: {
        if (KeyboardStore.symbols) {
            const page = KeyboardSymbols.pages[KeyboardStore.symbolPage]
                || KeyboardSymbols.pages[0]
            return [
                symbolRow(page.rows[0]),
                symbolRow(page.rows[1]),
                symbolRow(page.rows[2]),
                symbolRow(page.rows[3]),
                row4
            ]
        }
        return [
            KeyboardStore.fn ? fnRow0 : row0,
            row1, row2, row3, row4
        ]
    }

    function symbolRow(row) {
        const out = []
        for (let i = 0; i < row.length; i++) out.push({ text: row[i] })
        return out
    }

    function labelFor(key) {
        if (!key) return ""
        if (key.text !== undefined) return key.text
        if (key.action === "symbols") return KeyboardStore.symbols ? "ABC" : "123"
        if (key.label !== undefined) return key.label
        if (key.code === 57) return "espacio"
        if (key.code !== undefined) {
            const level = KeyboardStore.displayLevel()
            let text = KeyboardStore.labelFor(key.code, level)
            if (text === "") text = KeyboardStore.labelFor(key.code, 0)
            return text
        }
        return ""
    }

    function activeFor(key) {
        if (!key) return false
        // En modo simbolos se resaltan las letras acentuadas que pueden
        // completar la tilde pendiente, igual que en el layout normal.
        if (key.text !== undefined) {
            if (KeyboardStore.pendingDead === "") return false
            return KeyboardStore.compose[
                KeyboardStore.pendingDead + "|" + key.text] !== undefined
        }
        switch (key.action) {
        case "shift": return KeyboardStore.shift
        case "ctrl": return KeyboardStore.ctrl
        case "alt": return KeyboardStore.alt
        case "super": return KeyboardStore.superKey
        case "altgr": return KeyboardStore.altGr
        case "caps": return KeyboardStore.caps
        case "symbols": return KeyboardStore.symbols
        case "fn": return KeyboardStore.fn
        }
        if (key.code !== undefined && KeyboardStore.pendingDead !== "") {
            const level = KeyboardStore.displayLevel()
            return KeyboardStore.deadFor(key.code, level) === KeyboardStore.pendingDead
        }
        return false
    }

    function repeatableFor(key) {
        if (!key || key.action === undefined) return false
        return key.action === "backspace" || key.action === "delete"
            || key.action === "left" || key.action === "right"
            || key.action === "up" || key.action === "down"
    }

    function activate(key) {
        if (!key) return
        if (key.text !== undefined) KeyboardStore.pressText(key.text)
        else if (key.action !== undefined) KeyboardStore.action(key.action)
        else if (key.code !== undefined) KeyboardStore.pressCode(key.code)
    }

    readonly property string statusText: {
        if (KeyboardStore.pendingDead !== "")
            return (KeyboardStore.pendingLabel || "◌") + "  ·  esperando tecla"
        const parts = []
        if (KeyboardStore.shift) parts.push("Shift")
        if (KeyboardStore.ctrl) parts.push("Ctrl")
        if (KeyboardStore.alt) parts.push("Alt")
        if (KeyboardStore.superKey) parts.push("Super")
        if (KeyboardStore.altGr) parts.push("AltGr")
        if (KeyboardStore.caps) parts.push("CAPS")
        if (KeyboardStore.fn) parts.push("FN")
        return parts.join(" · ")
    }

    Text {
        visible: !KeyboardStore.symbols
        anchors.left: keysColumn.left
        anchors.leftMargin: panel.statusLeftMargin
        anchors.top: parent.top
        anchors.topMargin: panel.statusTop
        width: panel.statusWidth
        elide: Text.ElideRight
        font.family: Theme.fontFamily
        font.pixelSize: panel.statusFontSize
        color: KeyboardStore.loadError !== "" ? Theme.accentRedBright : Theme.textMuted
        text: {
            if (!KeyboardStore.ready) return "cargando layout…"
            if (KeyboardStore.loadError !== "") return "layout: " + KeyboardStore.loadError
            return KeyboardStore.layoutName + "  ·  " + KeyboardStore.layout
        }
    }

    // Pestanas del modo simbolos. Se saltan directo a la pagina elegida; la
    // tecla 123 del panel solo abre la primera. La etiqueta "simbolos" deja
    // claro que se salio de las letras.
    Row {
        id: symbolTabs
        visible: KeyboardStore.symbols
        anchors.left: keysColumn.left
        anchors.leftMargin: panel.statusLeftMargin
        anchors.top: parent.top
        anchors.topMargin: panel.statusTop
        spacing: Math.round(6 * panel.sf)

        Text {
            height: Math.round(18 * panel.sf)
            verticalAlignment: Text.AlignVCenter
            font.family: Theme.fontFamily
            font.pixelSize: panel.statusFontSize
            font.weight: Theme.fontWeightMedium
            color: Theme.textMuted
            text: "símbolos"
        }

        Repeater {
            model: KeyboardSymbols.pages

            delegate: Rectangle {
                required property var modelData
                required property int index

                readonly property bool active: index === KeyboardStore.symbolPage

                width: Math.round(38 * panel.sf)
                height: Math.round(18 * panel.sf)
                radius: Math.round(4 * panel.sf)
                color: active ? Theme.accent
                    : (tabArea.containsMouse ? Theme.surfaceHover : Theme.surface)
                border.width: 1
                border.color: active ? Theme.accent : Theme.border

                Text {
                    anchors.centerIn: parent
                    font.family: Theme.fontFamily
                    font.pixelSize: Math.max(6, Math.round(9 * panel.sf))
                    font.weight: Theme.fontWeightMedium
                    color: parent.active ? Theme.background : Theme.textMuted
                    text: modelData.label
                }

                MouseArea {
                    id: tabArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: KeyboardStore.setSymbolPage(index)
                }
            }
        }
    }

    Text {
        anchors.right: keysColumn.right
        anchors.top: parent.top
        anchors.topMargin: panel.statusTop
        width: panel.statusRightWidth
        horizontalAlignment: Text.AlignRight
        elide: Text.ElideLeft
        font.family: Theme.fontFamily
        font.pixelSize: panel.statusFontSize
        font.weight: Theme.fontWeightMedium
        color: Theme.accent
        text: panel.statusText
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: panel.separatorTop
        width: panel.innerWidth
        height: 1
        color: Theme.surface
    }

    Column {
        id: keysColumn
        anchors.top: parent.top
        anchors.topMargin: panel.rowsTop
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: panel.keyGap

        Repeater {
            model: panel.activeRows

            delegate: Row {
                id: rowItem
                required property var modelData
                required property int index
                readonly property int rowIndex: index

                height: panel.rowHeight
                spacing: panel.keyGap

                Repeater {
                    model: rowItem.modelData

                    delegate: KeyboardKey {
                        required property var modelData
                        required property int index

                        readonly property var spec: modelData
                        readonly property int units: spec.units !== undefined ? spec.units : 1
                        readonly property string keyLabel: panel.labelFor(spec)

                        width: panel.unit * units + panel.keyGap * (units - 1)
                        height: panel.rowHeight
                        scaleFactor: panel.sf
                        label: keyLabel
                        active: panel.activeFor(spec)
                        repeatable: panel.repeatableFor(spec)
                        onTriggered: panel.activate(spec)
                    }
                }
            }
        }
    }
}
