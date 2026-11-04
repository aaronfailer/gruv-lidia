import Quickshell
import Quickshell.Wayland
import QtQuick

PanelWindow {
    id: root

    property url sheetSource
    property int extra: 30
    property int extraHeightFactor: 2
    property int closeDelay: 300
    property bool slideVertical: false
    property int reposTopOffset: 0
    property bool open: false
    property Item anchorItem: null

    readonly property int _sheetWidth: loader.item?.sheetWidth ?? 0
    readonly property int _sheetHeight: (loader.item?.lipHeight ?? 0) + (loader.item?.bodyHeight ?? 0)
    property bool searchActive: loader.item?.searchActive ?? false
    property Item sheetItem: loader.item

    property bool _windowVisible: false
    visible: _windowVisible

    signal requestClose()

    implicitWidth: _sheetWidth
    implicitHeight: _sheetHeight + extra * extraHeightFactor
    color: "transparent"
    focusable: true

    anchors { left: true; top: true }
    WlrLayershell.layer: WlrLayer.Overlay
    margins.left: 36
    margins.top: _reposTop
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

    function _computeReposTop() {
        if (!open || !anchorItem) return
        const crudo = anchorItem.y + anchorItem.height / 2 - implicitHeight / 2 + reposTopOffset
        // Sin este clamp un panel se sale de pantalla: los reposTopOffset son
        // fijos pero el ancla se mueve con el alto dinamico de TaskWidget y la
        // hoja cambia de alto segun los datos.
        _reposTop = Math.max(0, Math.min(crudo, _screenHeight() - implicitHeight))
    }

    onOpenChanged: {
        if (open) {
            _computeReposTop()
            root._windowVisible = true
            focusTimer.restart()
        }
    }

    onAnchorItemChanged: _computeReposTop()
    onImplicitHeightChanged: _computeReposTop()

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
            if (root.open && loader.item && loader.item.forceSearchFocus)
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

        Loader {
            id: loader
            source: root.sheetSource
            x: root.slideVertical ? 0 : (root.open ? 0 : -root._sheetWidth)
            y: root.slideVertical ? (root.open ? 0 : -root._sheetHeight) : 0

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
