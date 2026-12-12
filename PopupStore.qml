pragma Singleton
import QtQuick

// Fuente unica de verdad del hueco del borde de la barra izquierda.
//
// Antes LeftBar calculaba el hueco desde las anclas de cada icono, con un
// margen fijo de 15 y una foto del ultimo cierre (_captureClosing). Eso
// duplicaba la logica de posicionamiento de PopupShell y se rompia en cuanto
// cambiaba el flare, el offset o la animacion.
//
// Aca cada PopupShell se registra y publica su geometria REAL de hoja
// (incluida la animacion y el arrastre). LeftBar solo consume `gaps`.
QtObject {
    // Lo fija LeftBar al instanciarse. Las hojas que no cuelgan de la barra
    // (reproductor, clima, etc.) quedan fuera por su posicion X.
    property int barEdge: 36

    property var _popups: []

    // Rangos Y, en coordenadas de pantalla, donde el borde debe cortarse.
    property var gaps: []

    // Ultima altura estable de cada hoja. Varias hojas (volumen, bluetooth,
    // impresora, wallpaper, bandeja, latencia) miden menos en el primer frame
    // porque su panel todavia no acomodo el contenido: el borde se recortaba
    // corto y saltaba cuando la hoja crecia. Con la altura recordada el primer
    // frame ya usa la medida final.
    property var heightCache: ({})

    function rememberHeight(source, height) {
        if (!source || !(height > 0)) return
        if (heightCache[source] === height) return
        const o = Object.assign({}, heightCache)
        o[source] = height
        heightCache = o
    }

    function cachedHeight(source) {
        return (source && heightCache[source]) ? heightCache[source] : 0
    }

    function register(popup) {
        if (!popup || _popups.indexOf(popup) >= 0) return
        const a = _popups.slice()
        a.push(popup)
        _popups = a
        recompute()
    }

    function unregister(popup) {
        const i = _popups.indexOf(popup)
        if (i < 0) return
        const a = _popups.slice()
        a.splice(i, 1)
        _popups = a
        recompute()
    }

    function updated() {
        recompute()
    }

    function recompute() {
        const raw = []
        for (let i = 0; i < _popups.length; i++) {
            const p = _popups[i]
            if (!p || !p.sheetGap) continue
            raw.push({ start: p.sheetGap.start, end: p.sheetGap.end })
        }
        raw.sort(function(a, b) { return a.start - b.start })

        // Dos hojas pueden solaparse durante la transicion (una cerrandose y
        // otra abriendose). Se unen para que el Canvas no pinte sobre el hueco.
        const merged = []
        for (let j = 0; j < raw.length; j++) {
            const g = raw[j]
            if (merged.length > 0 && g.start <= merged[merged.length - 1].end + 1) {
                merged[merged.length - 1].end = Math.max(merged[merged.length - 1].end, g.end)
            } else {
                merged.push({ start: g.start, end: g.end })
            }
        }
        gaps = merged
    }
}
