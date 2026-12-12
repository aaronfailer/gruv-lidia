import Quickshell
import Quickshell.Wayland
import QtQuick
import "."

PanelWindow {
    id: root

    property url sheetSource
    property int extra: 30
    property int extraHeightFactor: 2
    property int closeDelay: 300
    property bool slideVertical: false
    // Animacion de profundidad: la hoja aparece desde el fondo (escala +
    // opacidad) y se hunde al cerrar, en vez de deslizarse desde un borde.
    // Solo la usa el teclado; el resto conserva el deslizamiento de siempre.
    property bool depthAnimation: false
    property int reposTopOffset: 0
    property bool open: false
    property Item anchorItem: null
    // El teclado en pantalla necesita un popup que NO tome foco de teclado:
    // asi el foco se queda en el campo de texto de la ventana de atras y
    // wtype puede escribir ahi. El resto de las hojas sigue enfocando igual.
    property bool takeFocus: true

    // Hoja movible: la ventana deja de colgar del icono y pasa a tener una
    // posicion libre que se arrastra con el handle de la esquina superior
    // izquierda. Se recuerda durante la sesion (al reiniciar vuelve al icono).
    property bool draggable: false

    // Hoja redimensionable: el handle de la esquina inferior derecha cambia
    // contentScale, que la hoja usa para recalcular sus medidas. Solo funciona
    // con hojas que declaran `scaleFactor` (el teclado).
    property bool resizable: false
    property real minScale: 0.7
    property real maxScale: 1.8
    property real contentScale: 1.0

    readonly property int _sheetWidth: loader.item?.sheetWidth ?? 0
    readonly property int _sheetHeight: (loader.item?.lipHeight ?? 0) + (loader.item?.bodyHeight ?? 0)
    property bool searchActive: loader.item?.searchActive ?? false
    property Item sheetItem: loader.item

    // ── Geometria real de la hoja ──────────────────────────────
    // Es la unica fuente de verdad para el hueco del borde de LeftBar.
    // Se lee la posicion de la ventana (margins) mas el desplazamiento de la
    // animacion (loader.x/y), no el ancla del icono: asi sigue a la hoja
    // mientras se despliega, se cierra o se arrastra.
    readonly property int sheetGlobalX: root.margins.left + loader.x
    readonly property int sheetGlobalY: root.margins.top + root.extra + loader.y

    // El flare se dibuja fuera del cuerpo (SheetCanvas). Se lee de la hoja
    // cuando lo declara; 15 es el valor historico de las hojas actuales.
    readonly property int sheetFlare: (loader.item && loader.item.flare !== undefined)
                                      ? loader.item.flare : 15

    // Varias hojas miden de menos en el primer frame: su panel todavia no
    // acomodo el contenido (o las miniaturas/listas llegan despues). Mientras
    // tanto PopupShell centra la ventana con esa altura provisional, asi que
    // hay que corregir tambien el Y. La ultima altura estable evita el salto.
    readonly property int _gapHeight: {
        const live = root._sheetHeight
        if (!root.open || live <= 0) return live
        const cached = PopupStore.cachedHeight(root.sheetSource)
        return (cached > 0 && live < cached) ? cached : live
    }
    readonly property int _gapY: {
        if (!root.open) return root.sheetGlobalY
        const cached = PopupStore.cachedHeight(root.sheetSource)
        if (cached <= 0 || root._sheetHeight >= cached) return root.sheetGlobalY
        // _reposTop centra con -implicitHeight/2: si la altura final es mayor,
        // el borde de arriba sube la mitad de la diferencia.
        return root.sheetGlobalY + Math.round((root._sheetHeight - cached) / 2)
    }

    readonly property var _rawSheetGap: {
        const gx = root.sheetGlobalX
        const gy = root._gapY
        const gw = root._sheetWidth
        const gh = root._gapHeight
        const fl = root.sheetFlare
        if (!root._windowVisible || gw <= 0 || gh <= 0) return null
        // Si la hoja se arrastro lejos de la barra, el borde queda continuo.
        if (gx > PopupStore.barEdge + 2) return null
        return { start: Math.max(0, gy - fl), end: gy + gh + fl }
    }

    // En el primer frame de la primera apertura no hay altura recordada.
    // Durante el despliegue se conserva el envelope del hueco: cuando la hoja
    // crece, el borde crece con ella en el mismo frame y no se queda corto.
    property bool _settling: false
    property var _gapEnvelope: null
    property var _publishedGap: null
    readonly property var sheetGap: root._publishedGap

    function _publishGap() {
        const raw = root._rawSheetGap
        let g = raw
        if (root._settling && raw) {
            const e = root._gapEnvelope
            g = e ? { start: Math.min(e.start, raw.start), end: Math.max(e.end, raw.end) }
                  : { start: raw.start, end: raw.end }
            root._gapEnvelope = g
        }
        const old = root._publishedGap
        if ((!old && !g) || (old && g && old.start === g.start && old.end === g.end)) return
        root._publishedGap = g
        // Directo: esperar a on_PublishedGapChanged deja el borde un frame atras.
        PopupStore.updated()
    }

    Timer {
        id: settleTimer
        interval: 450
        onTriggered: root._settling = false
    }

    on_RawSheetGapChanged: root._publishGap()
    on_SettlingChanged: { if (!root._settling) { root._gapEnvelope = null; root._publishGap() } }
    Component.onCompleted: PopupStore.register(root)
    Component.onDestruction: PopupStore.unregister(root)

    // Medidas base de la hoja sin escalar (las declara la hoja).
    readonly property real _baseSheetWidth: loader.item?.baseWidth ?? 680
    readonly property real _baseSheetHeight: loader.item?.baseHeight ?? 320

    // Estado del arrastre / redimensionado.
    property int _freeLeft: 36
    property int _freeTop: 0
    property bool _freeInit: false
    property real _grabX: 0
    property real _grabY: 0
    property real _grabScale: 1.0

    property bool _windowVisible: false
    visible: _windowVisible

    // 0 = fondo, 1 = frente. La capa de animacion traduce esto a escala y
    // opacidad. El Behavior se desactiva en las hojas que no usan profundidad
    // para no tocar su animacion de deslizamiento.
    property real _depth: open ? 1.0 : 0.0
    Behavior on _depth {
        enabled: root.depthAnimation
        NumberAnimation {
            duration: root.open ? 240 : 180
            easing.type: root.open ? Easing.OutCubic : Easing.InCubic
            onRunningChanged: {
                if (!running && !root.open) root._windowVisible = false
            }
        }
    }

    signal requestClose()

    implicitWidth: _sheetWidth
    implicitHeight: _sheetHeight + extra * extraHeightFactor
    color: "transparent"
    focusable: takeFocus

    anchors { left: true; top: true }
    WlrLayershell.layer: WlrLayer.Overlay
    // Con draggable la posicion sale del arrastre; sin draggable sigue
    // colgando del icono como siempre.
    margins.left: draggable ? _freeLeft : 36
    margins.top: draggable ? _freeTop : _reposTop
    exclusiveZone: -1

    property int _reposTop: 0

    // Alto de la pantalla para clampear. root.height no sirve: este PanelWindow
    // define implicitHeight, asi que su height es el de la hoja, no el de la
    // pantalla. Quickshell.screens expone width/height directo (no geometry).
    // Con varias pantallas clampea contra la primera, que es un supuesto
    // razonable porque la barra vive en una sola.
    function _screenHeight() {
        const s = Quickshell.screens
        return (s && s.length > 0) ? s[0].height : root.height
    }

    function _screenWidth() {
        const s = Quickshell.screens
        return (s && s.length > 0) ? s[0].width : root.width
    }

    // Una hoja arrastrada ya no sigue al icono: si el alto de la hoja cambia
    // (datos, resize) no debe volver sola a la posicion original.
    function _computeReposTop() {
        if (!open || !anchorItem || (draggable && _freeInit)) return
        // Hoja todavia no cargada: onItemChanged recalcula al instantiar.
        if (!loader.item) return
        const crudo = anchorItem.y + anchorItem.height / 2 - implicitHeight / 2 + reposTopOffset
        // Sin este clamp un panel se sale de pantalla: los reposTopOffset son
        // fijos pero el ancla se mueve con el alto dinamico de TaskWidget y la
        // hoja cambia de alto segun los datos.
        _reposTop = Math.max(0, Math.min(crudo, _screenHeight() - implicitHeight))
    }

    // Mantiene la ventana entera dentro de la pantalla. Se usa al abrir y al
    // cambiar el tamano, no durante el arrastre (ahi el clamp va en el move).
    function _clampFree() {
        _freeLeft = Math.max(0, Math.min(_freeLeft, _maxLeft()))
        _freeTop = Math.max(0, Math.min(_freeTop, _maxTop()))
    }

    function _maxLeft() { return Math.max(0, _screenWidth() - implicitWidth) }
    function _maxTop() { return Math.max(0, _screenHeight() - implicitHeight) }

    // Escala maxima que entra en pantalla sin mover la esquina superior
    // izquierda. Asi el resize nunca empuja el panel fuera de la pantalla.
    function _scaleLimit() {
        const lx = Math.max(0, _freeLeft)
        const ty = Math.max(0, _freeTop)
        const extraY = extra * extraHeightFactor
        return Math.min(
            (_screenWidth() - lx) / _baseSheetWidth,
            (_screenHeight() - ty - extraY) / _baseSheetHeight
        )
    }

    onOpenChanged: {
        if (open) {
            _gapEnvelope = null
            _settling = true
            settleTimer.restart()
            _computeReposTop()
            if (draggable) {
                if (!_freeInit) {
                    _freeLeft = 36
                    _freeTop = _reposTop
                    _freeInit = true
                }
                _clampFree()
            }
            root._windowVisible = true
            if (takeFocus) focusTimer.restart()
        } else {
            _settling = false
            if (root._sheetHeight > 0)
                PopupStore.rememberHeight(root.sheetSource, root._sheetHeight)
        }
    }

    onAnchorItemChanged: _computeReposTop()
    onImplicitWidthChanged: { if (draggable && _freeInit) _clampFree() }
    onImplicitHeightChanged: {
        if (draggable && _freeInit) _clampFree()
        else _computeReposTop()
        if (root.open && root._sheetHeight > 0)
            PopupStore.rememberHeight(root.sheetSource, root._sheetHeight)
    }

    // anchorItem.y no es una propiedad del PopupShell, asi que ningun handler
    // de arriba se dispara cuando el widget se mueve. Sin esto un panel ya
    // abierto se queda en la posicion vieja. Se daba con el panel de servicios,
    // cuyo widget cuelga de recordIndicator y sube o baja con el alto dinamico
    // de TaskWidget cada vez que se abre o cierra una ventana.
    Connections {
        target: root.anchorItem
        function onYChanged() { root._computeReposTop() }
        function onHeightChanged() { root._computeReposTop() }
    }

    Timer {
        id: focusTimer
        interval: 150
        onTriggered: {
            // requestActivate() NO existe en Quickshell (QsWindow solo expone
            // itemPosition/itemRect/mapFromItem). Llamarlo lanzaba un TypeError
            // que abortaba este handler, asi que forceSearchFocus() nunca se
            // ejecutaba y el foco de busqueda del popup no funcionaba.
            if (root.open && root.takeFocus && loader.item && loader.item.forceSearchFocus)
                loader.item.forceSearchFocus()
        }
    }

    Item {
        id: sheetContainer
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.topMargin: root.extra
        height: root._sheetHeight
        width: root._sheetWidth
        clip: false

        HoverHandler {
            enabled: root.closeDelay > 0
            onHoveredChanged: {
                if (!hovered) closeTimer.start()
                else closeTimer.stop()
            }
        }

        // Capa que agrupa la hoja y los handles para que la animacion de
        // profundidad los escale y desvanezca juntos. En el resto de las hojas
        // queda en escala 1 y opacidad 1, asi que no cambia nada.
        Item {
            id: animLayer
            anchors.fill: parent
            transformOrigin: Item.Center
            scale: root.depthAnimation ? (0.84 + 0.16 * root._depth) : 1.0
            opacity: root.depthAnimation ? root._depth : 1.0

        Loader {
            id: loader
            source: root.sheetSource
            // Carga diferida: la hoja (y su store, timers y backend) solo
            // existe mientras el popup esta abierto o termina su animacion
            // de cierre. Antes `source` fijo + `active` por default
            // instanciaba las 16 hojas al arrancar, todas en RAM aunque
            // nunca se abrieran.
            active: root.open || root._windowVisible
            x: root.depthAnimation ? 0
                : (root.slideVertical ? 0 : (root.open ? 0 : -root._sheetWidth))
            y: root.depthAnimation ? 0
                : (root.slideVertical ? (root.open ? 0 : -root._sheetHeight) : 0)

            Behavior on x {
                NumberAnimation {
                    duration: 380
                    easing.type: Easing.OutCubic
                    onRunningChanged: {
                        if (!running && !root.open)
                            root._windowVisible = false
                    }
                }
            }

            Behavior on y {
                NumberAnimation {
                    duration: 380
                    easing.type: Easing.OutCubic
                    onRunningChanged: {
                        if (!running && !root.open)
                            root._windowVisible = false
                    }
                }
            }

            onItemChanged: {
                if (!loader.item) return
                if (loader.item.requestClose)
                    loader.item.requestClose.connect(root.requestClose)
                // Contrato generico de "abierto": si la hoja declara esa
                // propiedad, la mantengo sincronizada con el estado real del
                // popup (root.open). Las 14 hojas que no la tienen no se ven
                // afectadas por el check de la linea siguiente.
                //
                // Es mas fiable que leer Window.window dentro de la hoja: ese
                // patron falla en silencio cuando la Window todavia no existe
                // al instanciar la hoja, y saldria con abierto=false para
                // siempre. A LatencyPanel le paso abierto porque la sonda de
                // colchon solo debe correr con el popup abierto.
                if (loader.item.abierto !== undefined)
                    loader.item.abierto = Qt.binding(() => root.open)
                // Contrato de escala: si la hoja declara scaleFactor, el handle
                // de resize la maneja desde aca y la hoja recalcula sus medidas.
                if (loader.item.scaleFactor !== undefined)
                    loader.item.scaleFactor = Qt.binding(() => root.contentScale)
                // La primera vez que se carga la hoja no hay implicitHeight
                // todavia: se recalcula la posicion con el alto real.
                if (root.open) root._computeReposTop()
            }
        }

        // ── Handles de la hoja ──────────────────────────────────
        // Viven en sheetContainer (coordenadas de la hoja) para quedar dentro
        // del cuerpo del panel y no en el margen transparente de la ventana.
        // Suman loader.x/y para acompanar la animacion de entrada.
        Rectangle {
            id: dragHandle
            visible: root.draggable
            width: Math.round(Math.max(16, Math.min(26, 22 * root.contentScale)))
            height: width
            radius: width / 2
            x: Math.round(Math.max(6, Math.min(14, 12 * root.contentScale))) + loader.x
            y: Math.round(Math.max(3, Math.min(8, 5 * root.contentScale))) + loader.y
            color: dragArea.containsMouse ? Theme.surfaceHover : Theme.surface
            border.width: 1
            border.color: dragArea.containsMouse ? Theme.accent : Theme.border

            // Grip de 6 puntitos (no depende de glifos de la fuente).
            Grid {
                anchors.centerIn: parent
                columns: 2
                rowSpacing: Math.max(2, Math.round(2 * root.contentScale))
                columnSpacing: rowSpacing
                Repeater {
                    model: 6
                    Rectangle {
                        width: Math.max(2, Math.round(2 * root.contentScale))
                        height: width
                        radius: width / 2
                        color: dragArea.containsMouse ? Theme.accent : Theme.textMuted
                    }
                }
            }

            MouseArea {
                id: dragArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.SizeAllCursor
                // Formula autocorregida: se recalcula desde la posicion actual
                // de la ventana en cada movimiento, asi el lag del compositor
                // al reposicionar la layer surface no acumula error.
                onPressed: function(mouse) {
                    const p = dragArea.mapToItem(sheetContainer, mouse.x, mouse.y)
                    root._grabX = p.x
                    root._grabY = p.y
                }
                onPositionChanged: function(mouse) {
                    if (!pressed) return
                    const p = dragArea.mapToItem(sheetContainer, mouse.x, mouse.y)
                    root._freeLeft = Math.round(Math.max(0, Math.min(
                        root._freeLeft + p.x - root._grabX, root._maxLeft())))
                    root._freeTop = Math.round(Math.max(0, Math.min(
                        root._freeTop + p.y - root._grabY, root._maxTop())))
                }
            }
        }

        Rectangle {
            id: resizeHandle
            visible: root.resizable
            width: Math.round(Math.max(16, Math.min(26, 20 * root.contentScale)))
            height: width
            radius: width / 2
            x: sheetContainer.width - width
                - Math.round(Math.max(5, Math.min(9, 8 * root.contentScale))) + loader.x
            y: sheetContainer.height - height
                - Math.round(Math.max(5, Math.min(9, 8 * root.contentScale))) + loader.y
            color: (resizeArea.containsMouse || resizeArea.pressed) ? Theme.surfaceHover : Theme.surface
            border.width: 1
            border.color: (resizeArea.containsMouse || resizeArea.pressed) ? Theme.accent : Theme.border

            // Icono de tamano: flecha diagonal de doble punta dibujada a mano.
            // La fuente no trae ⤢ ni ⛶, asi que un glifo seria fragil.
            Canvas {
                id: sizeGlyph
                anchors.centerIn: parent
                width: Math.round(parent.width * 0.56)
                height: width
                property color glyphColor: (resizeArea.containsMouse || resizeArea.pressed)
                    ? Theme.accent : Theme.textMuted
                onGlyphColorChanged: requestPaint()
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    ctx.clearRect(0, 0, width, height)
                    const r = Math.min(width, height) / 2 - 1
                    if (r <= 1) return
                    const cx = width / 2
                    const cy = height / 2
                    const ux = Math.SQRT1_2
                    const uy = -Math.SQRT1_2
                    const x1 = cx - ux * r, y1 = cy - uy * r
                    const x2 = cx + ux * r, y2 = cy + uy * r
                    const len = r * 0.55
                    const ang = Math.atan2(y2 - y1, x2 - x1)
                    ctx.strokeStyle = glyphColor
                    ctx.lineWidth = Math.max(1, Math.round(height / 9))
                    ctx.lineCap = "round"
                    ctx.beginPath()
                    ctx.moveTo(x1, y1)
                    ctx.lineTo(x2, y2)
                    // Puntas: dos barbas a +/- 0.5 rad de la direccion.
                    for (let s = 0; s < 2; s++) {
                        const a = ang + Math.PI + (s === 0 ? -0.5 : 0.5)
                        ctx.moveTo(x2, y2)
                        ctx.lineTo(x2 + Math.cos(a) * len, y2 + Math.sin(a) * len)
                        const b = ang + (s === 0 ? -0.5 : 0.5)
                        ctx.moveTo(x1, y1)
                        ctx.lineTo(x1 + Math.cos(b) * len, y1 + Math.sin(b) * len)
                    }
                    ctx.stroke()
                }
            }

            MouseArea {
                id: resizeArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.SizeFDiagCursor
                onPressed: function(mouse) {
                    const p = resizeArea.mapToItem(sheetContainer, mouse.x, mouse.y)
                    root._grabX = p.x
                    root._grabY = p.y
                    root._grabScale = root.contentScale
                }
                onPositionChanged: function(mouse) {
                    if (!pressed) return
                    const p = resizeArea.mapToItem(sheetContainer, mouse.x, mouse.y)
                    // La esquina superior izquierda queda fija; se toma el eje
                    // con mas movimiento para que el arrastre diagonal se
                    // sienta natural y la proporcion se mantenga.
                    const dw = p.x - root._grabX
                    const dh = (p.y - root._grabY) * (root._baseSheetWidth / root._baseSheetHeight)
                    const delta = Math.abs(dw) >= Math.abs(dh) ? dw : dh
                    const raw = root._grabScale + delta / root._baseSheetWidth
                    root.contentScale = Math.max(root.minScale,
                        Math.min(root.maxScale, Math.min(raw, root._scaleLimit())))
                }
            }
        }
        }
    }

    Timer {
        id: closeTimer
        interval: root.searchActive ? 800 : root.closeDelay
        repeat: false
        onTriggered: root.requestClose()
    }
}
