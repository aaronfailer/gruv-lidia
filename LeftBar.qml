import Quickshell
import QtQuick
import "."

PanelWindow {
    id: panel
    focusable: true
    anchors {
        top: true
        left: true
        bottom: true
    }
    readonly property int barWidth: 36
    readonly property int iconSpacing: 10
    property alias taskOpen: taskWidget.overflowOpen
    property alias calendarOpen: clock.calendarOpen
    property alias trayOpen: trayWidget.trayOpen
    property alias volumeOpen: volumeWidget.volumeOpen
    property alias latencyOpen: latencyWidget.latencyOpen
    property alias wallpaperOpen: wallpaperWidget.wallpaperOpen
    property alias menuOpen: menuWidget.menuOpen
    property alias powerOpen: powerWidget.powerOpen
    property alias bluetoothOpen: bluetoothWidget.bluetoothOpen
    property alias internetOpen: internetWidget.internetOpen
    property alias printerOpen: printerWidget.printerOpen
    property alias fileOpen: fileWidget.fileOpen
    property alias colorEditorOpen: colorEditorWidget.colorEditorOpen
    property alias updateOpen: updateWidget.updateOpen
    property alias serviceOpen: serviceWidget.serviceOpen
    property alias streamOpen: streamWidget.streamOpen
    onFileOpenChanged: { if (fileOpen) closeOtherPopups([]) }
    implicitWidth: barWidth
    property int borderTopInset: 0
    property int borderBottomInset: 0
    property var _skipRegions: []
    property var _closingSkip: null
    property int _repaintTick: 0

    function closeOtherPopups(dontClose) {
        var map = [
            { obj: clock, prop: "calendarOpen" },
            { obj: trayWidget, prop: "trayOpen" },
            { obj: taskWidget, prop: "overflowOpen" },
            { obj: volumeWidget, prop: "volumeOpen" },
            { obj: latencyWidget, prop: "latencyOpen" },
            { obj: wallpaperWidget, prop: "wallpaperOpen" },
            { obj: menuWidget, prop: "menuOpen" },
            { obj: powerWidget, prop: "powerOpen" },
            { obj: bluetoothWidget, prop: "bluetoothOpen" },
            { obj: internetWidget, prop: "internetOpen" },
            { obj: printerWidget, prop: "printerOpen" },
            { obj: colorEditorWidget, prop: "colorEditorOpen" },
            { obj: updateWidget, prop: "updateOpen" },
            { obj: serviceWidget, prop: "serviceOpen" },
            // Va al final del mapa a proposito: el indice de este mapa es el
            // que se pasa en closeOtherPopups([i]) de cada hoja, y agregar el
            // widget en el medio renumeraria todos los handlers existentes.
            { obj: streamWidget, prop: "streamOpen" }
        ]
        for (var i = 0; i < map.length; i++) {
            if (dontClose.indexOf(i) < 0)
                map[i].obj[map[i].prop] = false
        }
    }

    function _captureClosing(popup, anchor) {
        var pt = anchor.mapToItem(barCol, 0, 0)
        var ah = anchor.height
        var ph = popup.implicitHeight
        var offset = popup.reposTopOffset || 0
        _closingSkip = { start: Math.max(0, pt.y + ah / 2 - ph / 2 + 15 + offset), end: pt.y + ah / 2 + ph / 2 - 15 + offset }
        _computeSkip()
    }

    function _computeSkip() {
        var items = [
            { open: clock.calendarOpen, anchor: calendarAnchor, popup: calendarPopup },
            { open: trayWidget.trayOpen, anchor: trayAnchor, popup: trayPopup },
            { open: taskWidget.overflowOpen, anchor: taskAnchor, popup: taskPopup },
            { open: volumeWidget.volumeOpen, anchor: volumeAnchor, popup: volumePopup },
            { open: latencyWidget.latencyOpen, anchor: latencyAnchor, popup: latencyPopup },
            { open: wallpaperWidget.wallpaperOpen, anchor: wallpaperAnchor, popup: wallpaperPopup },
            { open: menuWidget.menuOpen, anchor: menuAnchor, popup: menuPopup },
            { open: powerWidget.powerOpen, anchor: powerAnchor, popup: powerPopup },
            { open: bluetoothWidget.bluetoothOpen, anchor: bluetoothAnchor, popup: bluetoothPopup },
            { open: internetWidget.internetOpen, anchor: internetAnchor, popup: internetPopup },
            { open: printerWidget.printerOpen, anchor: printerAnchor, popup: printerPopup },
            { open: colorEditorWidget.colorEditorOpen, anchor: colorEditorAnchor, popup: colorEditorPopup },
            { open: updateWidget.updateOpen, anchor: updateAnchor, popup: updatePopup },
            { open: serviceWidget.serviceOpen, anchor: serviceAnchor, popup: servicePopup },
            { open: streamWidget.streamOpen, anchor: streamAnchor, popup: streamPopup }
        ]
        var regions = []
        for (var i = 0; i < items.length; i++) {
            var item = items[i]
            if (item.open && item.anchor && item.popup) {
                var pt = item.anchor.mapToItem(barCol, 0, 0)
                var ah = item.anchor.height
                var ph = item.popup.implicitHeight
                var offset = item.popup.reposTopOffset || 0
                regions.push({ start: Math.max(0, pt.y + ah / 2 - ph / 2 + 15 + offset), end: pt.y + ah / 2 + ph / 2 - 15 + offset })
            }
        }
        if (_closingSkip) regions.push(_closingSkip)
        _skipRegions = regions
        _repaintTick++
    }

    onCalendarOpenChanged: { if (clock.calendarOpen) _computeSkip(); else _captureClosing(calendarPopup, calendarAnchor) }
    onTrayOpenChanged: { if (trayWidget.trayOpen) _computeSkip(); else _captureClosing(trayPopup, trayAnchor) }
    onTaskOpenChanged: { if (taskWidget.overflowOpen) _computeSkip(); else _captureClosing(taskPopup, taskAnchor) }
    onVolumeOpenChanged: { if (volumeWidget.volumeOpen) _computeSkip(); else _captureClosing(volumePopup, volumeAnchor) }
    onLatencyOpenChanged: { if (latencyWidget.latencyOpen) _computeSkip(); else _captureClosing(latencyPopup, latencyAnchor) }
    onWallpaperOpenChanged: { if (wallpaperWidget.wallpaperOpen) _computeSkip(); else _captureClosing(wallpaperPopup, wallpaperAnchor) }
    onMenuOpenChanged: { if (menuWidget.menuOpen) _computeSkip(); else _captureClosing(menuPopup, menuAnchor) }
    onPowerOpenChanged: { if (powerWidget.powerOpen) _computeSkip(); else _captureClosing(powerPopup, powerAnchor) }
    onBluetoothOpenChanged: { if (bluetoothWidget.bluetoothOpen) _computeSkip(); else _captureClosing(bluetoothPopup, bluetoothAnchor) }
    onInternetOpenChanged: { if (internetWidget.internetOpen) _computeSkip(); else _captureClosing(internetPopup, internetAnchor) }
    onPrinterOpenChanged: { if (printerWidget.printerOpen) _computeSkip(); else _captureClosing(printerPopup, printerAnchor) }
    onColorEditorOpenChanged: { if (colorEditorWidget.colorEditorOpen) _computeSkip(); else _captureClosing(colorEditorPopup, colorEditorAnchor) }
    onUpdateOpenChanged: { if (updateWidget.updateOpen) _computeSkip(); else _captureClosing(updatePopup, updateAnchor) }
    onServiceOpenChanged: { if (serviceWidget.serviceOpen) _computeSkip(); else _captureClosing(servicePopup, serviceAnchor) }
    onStreamOpenChanged: { if (streamWidget.streamOpen) _computeSkip(); else _captureClosing(streamPopup, streamAnchor) }

    Rectangle {
        anchors.fill: parent
        color: Theme.background
    }

    Canvas {
        anchors.fill: parent
        property int _tick: Theme.isDark ? 1 : 0
        on_TickChanged: requestPaint()
        property int _rt: _repaintTick
        on_RtChanged: requestPaint()
        onPaint: {
            var ctx = getContext("2d")
            var w = width - 1
            var h = height

            ctx.strokeStyle = Theme.border
            ctx.lineWidth = 2
            ctx.beginPath()

            if (_skipRegions.length === 0) {
                ctx.moveTo(w, borderTopInset)
                ctx.lineTo(w, h - borderBottomInset)
            } else {
                var sorted = _skipRegions.slice().sort(function(a, b) { return a.start - b.start })
                var cursor = borderTopInset
                for (var s = 0; s < sorted.length; s++) {
                    var reg = sorted[s]
                    if (reg.start > cursor) {
                        ctx.moveTo(w, cursor)
                        ctx.lineTo(w, reg.start)
                    }
                    cursor = Math.max(cursor, reg.end)
                }
                if (cursor < h - borderBottomInset) {
                    ctx.moveTo(w, cursor)
                    ctx.lineTo(w, h - borderBottomInset)
                }
            }
            ctx.stroke()

            ctx.fillStyle = Theme.background
            for (var r = 0; r < _skipRegions.length; r++) {
                var sr = _skipRegions[r]
                ctx.fillRect(w - 1, sr.start - 1, 2, sr.end - sr.start + 2)
            }
        }
    }

    PopupGeometryConnections {
        popup: calendarPopup
        enabled: clock.calendarOpen
        onPopupHeightChanged: _computeSkip()
    }
    PopupGeometryConnections {
        popup: trayPopup
        enabled: trayWidget.trayOpen
        onPopupHeightChanged: _computeSkip()
    }
    PopupGeometryConnections {
        popup: taskPopup
        enabled: taskWidget.overflowOpen
        onPopupHeightChanged: _computeSkip()
    }
    PopupGeometryConnections {
        popup: volumePopup
        enabled: volumeWidget.volumeOpen
        onPopupHeightChanged: _computeSkip()
    }
    PopupGeometryConnections {
        popup: latencyPopup
        enabled: latencyWidget.latencyOpen
        onPopupHeightChanged: _computeSkip()
    }
    PopupGeometryConnections {
        popup: wallpaperPopup
        enabled: wallpaperWidget.wallpaperOpen
        onPopupHeightChanged: _computeSkip()
    }
    PopupGeometryConnections {
        popup: menuPopup
        enabled: menuWidget.menuOpen
        onPopupHeightChanged: _computeSkip()
    }
    PopupGeometryConnections {
        popup: powerPopup
        enabled: powerWidget.powerOpen
        onPopupHeightChanged: _computeSkip()
    }
    PopupGeometryConnections {
        popup: bluetoothPopup
        enabled: bluetoothWidget.bluetoothOpen
        onPopupHeightChanged: _computeSkip()
    }
    PopupGeometryConnections {
        popup: internetPopup
        enabled: internetWidget.internetOpen
        onPopupHeightChanged: _computeSkip()
    }
    PopupGeometryConnections {
        popup: printerPopup
        enabled: printerWidget.printerOpen
        onPopupHeightChanged: _computeSkip()
    }
    PopupGeometryConnections {
        popup: colorEditorPopup
        enabled: colorEditorWidget.colorEditorOpen
        onPopupHeightChanged: _computeSkip()
    }
    PopupGeometryConnections {
        popup: updatePopup
        enabled: updateWidget.updateOpen
        onPopupHeightChanged: _computeSkip()
    }
    PopupGeometryConnections {
        popup: servicePopup
        enabled: serviceWidget.serviceOpen
        onPopupHeightChanged: _computeSkip()
    }
    PopupGeometryConnections {
        popup: streamPopup
        enabled: streamWidget.streamOpen
        onPopupHeightChanged: _computeSkip()
    }

    Connections {
        target: calendarPopup
        function on_WindowVisibleChanged() { if (!calendarPopup._windowVisible && _closingSkip) { _closingSkip = null; _computeSkip() } }
    }
    Connections {
        target: trayPopup
        function on_WindowVisibleChanged() { if (!trayPopup._windowVisible && _closingSkip) { _closingSkip = null; _computeSkip() } }
    }
    Connections {
        target: taskPopup
        function on_WindowVisibleChanged() { if (!taskPopup._windowVisible && _closingSkip) { _closingSkip = null; _computeSkip() } }
    }
    Connections {
        target: volumePopup
        function on_WindowVisibleChanged() { if (!volumePopup._windowVisible && _closingSkip) { _closingSkip = null; _computeSkip() } }
    }
    Connections {
        target: latencyPopup
        function on_WindowVisibleChanged() { if (!latencyPopup._windowVisible && _closingSkip) { _closingSkip = null; _computeSkip() } }
    }
    Connections {
        target: wallpaperPopup
        function on_WindowVisibleChanged() { if (!wallpaperPopup._windowVisible && _closingSkip) { _closingSkip = null; _computeSkip() } }
    }
    Connections {
        target: menuPopup
        function on_WindowVisibleChanged() { if (!menuPopup._windowVisible && _closingSkip) { _closingSkip = null; _computeSkip() } }
    }
    Connections {
        target: powerPopup
        function on_WindowVisibleChanged() { if (!powerPopup._windowVisible && _closingSkip) { _closingSkip = null; _computeSkip() } }
    }
    Connections {
        target: bluetoothPopup
        function on_WindowVisibleChanged() { if (!bluetoothPopup._windowVisible && _closingSkip) { _closingSkip = null; _computeSkip() } }
    }
    Connections {
        target: internetPopup
        function on_WindowVisibleChanged() { if (!internetPopup._windowVisible && _closingSkip) { _closingSkip = null; _computeSkip() } }
    }
    Connections {
        target: printerPopup
        function on_WindowVisibleChanged() { if (!printerPopup._windowVisible && _closingSkip) { _closingSkip = null; _computeSkip() } }
    }
    Connections {
        target: colorEditorPopup
        function on_WindowVisibleChanged() { if (!colorEditorPopup._windowVisible && _closingSkip) { _closingSkip = null; _computeSkip() } }
    }
    Connections {
        target: updatePopup
        function on_WindowVisibleChanged() { if (!updatePopup._windowVisible && _closingSkip) { _closingSkip = null; _computeSkip() } }
    }
    Connections {
        target: servicePopup
        function on_WindowVisibleChanged() { if (!servicePopup._windowVisible && _closingSkip) { _closingSkip = null; _computeSkip() } }
    }
    Connections {
        target: streamPopup
        function on_WindowVisibleChanged() { if (!streamPopup._windowVisible && _closingSkip) { _closingSkip = null; _computeSkip() } }
    }

    Item {
        id: barCol
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        width: panel.barWidth

        TaskWidget {
            id: taskWidget
            anchors.top: barCol.top
            anchors.topMargin: 8
            anchors.horizontalCenter: barCol.horizontalCenter
        }

        RecordIndicator {
            id: recordIndicator
            // Fuera del grupo: va debajo, y conserva su propio chip. Si se
            // dejara entre dos widgets del grupo partiria el contour en dos.
            // Antes ocupaba 30px entre taskWidget y el grupo, asi que sigue
            // reservando los mismos 30px de alto.
            anchors.top: trayWidget.bottom
            anchors.topMargin: iconSpacing
            anchors.horizontalCenter: barCol.horizontalCenter
        }

        // Grupo del bloque de arriba: procesos en primer y segundo plano,
        // latencia, servicios, el toggle de transmision y el tray. TaskWidget no
        // se mueve de y=8, asi que taskAnchor y taskPopup quedan intactos.
        LatencyWidget {
            id: latencyWidget
            anchors.top: taskWidget.bottom
            anchors.topMargin: iconSpacing
            anchors.horizontalCenter: barCol.horizontalCenter
        }

        ServiceWidget {
            id: serviceWidget
            anchors.top: latencyWidget.bottom
            anchors.topMargin: iconSpacing
            anchors.horizontalCenter: barCol.horizontalCenter
        }

        // El toggle de Sunshine + Tailscale, justo debajo del widget de
        // procesos. Es parte del grupo: el contorno de abajo esta anclado a
        // trayWidget, asi que crece solo al meter este widget, y el indicador
        // de grabacion (anclado a trayWidget.bottom) baja esos mismos 40px.
        StreamWidget {
            id: streamWidget
            anchors.top: serviceWidget.bottom
            anchors.topMargin: iconSpacing
            anchors.horizontalCenter: barCol.horizontalCenter
        }

        // El tray va al final del grupo. Antes era la cabeza de la cadena de
        // abajo, y salio de ahi: el resto de la cadena cuelga hacia abajo desde
        // power, asi que ningun otro widget se movio.
        TrayWidget {
            id: trayWidget
            anchors.top: streamWidget.bottom
            anchors.topMargin: iconSpacing
            anchors.horizontalCenter: barCol.horizontalCenter
        }

        // Contour de este grupo. Mismo Theme.backgroundAlt que el grupo de
        // abajo, para que los dos se lean igual. Usa propiedades de Theme y no
        // hex, asi responde a los overrides.
        Rectangle {
            id: toolGroupBg
            anchors.top: taskWidget.top
            anchors.topMargin: -5
            anchors.bottom: trayWidget.bottom
            anchors.bottomMargin: -4
            anchors.horizontalCenter: barCol.horizontalCenter
            width: 30
            color: Theme.backgroundAlt
            radius: Theme.radius8
            z: -1
        }

        ClockWidget {
            id: clock
            anchors.centerIn: parent
        }

        Rectangle {
            anchors.top: clock.top
            anchors.topMargin: -5
            anchors.bottom: clock.bottom
            anchors.bottomMargin: -4
            anchors.horizontalCenter: barCol.horizontalCenter
            width: 30
            color: Theme.backgroundAlt
            radius: Theme.radius8
            z: -1
        }

        // trayWidget salio de la cadena: ahora esta en el grupo de arriba. La
        // cadena sigue armandose desde power hacia arriba, asi que volume queda
        // como cabeza y no se mueve nada mas.
        VolumeWidget {
            id: volumeWidget
            anchors.bottom: wallpaperWidget.top
            anchors.bottomMargin: iconSpacing
            anchors.horizontalCenter: barCol.horizontalCenter
        }

        WallpaperWidget {
            id: wallpaperWidget

            anchors.bottom: bluetoothWidget.top
            anchors.bottomMargin: iconSpacing
            anchors.horizontalCenter: barCol.horizontalCenter
        }

        BluetoothWidget {
            id: bluetoothWidget
            anchors.bottom: internetWidget.top
            anchors.bottomMargin: iconSpacing
            anchors.horizontalCenter: barCol.horizontalCenter
        }

        InternetWidget {
            id: internetWidget
            anchors.bottom: printerWidget.top
            anchors.bottomMargin: iconSpacing
            anchors.horizontalCenter: barCol.horizontalCenter
        }

        PrinterWidget {
            id: printerWidget
            anchors.bottom: colorEditorWidget.top
            anchors.bottomMargin: iconSpacing
            anchors.horizontalCenter: barCol.horizontalCenter
        }

        ColorEditorWidget {
            id: colorEditorWidget
            anchors.bottom: fileWidget.top
            anchors.bottomMargin: iconSpacing
            anchors.horizontalCenter: barCol.horizontalCenter
        }

        FileWidget {
            id: fileWidget
            anchors.bottom: menuWidget.top
            anchors.bottomMargin: iconSpacing
            anchors.horizontalCenter: barCol.horizontalCenter
            onToggle: function() {
                fileWidget.fileOpen = !fileWidget.fileOpen
            }
        }

        MenuWidget {
            id: menuWidget
            anchors.bottom: updateWidget.top
            anchors.bottomMargin: iconSpacing
            anchors.horizontalCenter: barCol.horizontalCenter
        }

        UpdateWidget {
            id: updateWidget
            anchors.bottom: powerWidget.top
            anchors.bottomMargin: iconSpacing
            anchors.horizontalCenter: barCol.horizontalCenter
        }

        Rectangle {
            id: iconGroupBg
            // Antes arrancaba en trayWidget.top; latencia y servicios se fueron
            // al grupo de arriba, asi que ahora el grupo arranca en volumen.
            anchors.top: volumeWidget.top
            anchors.topMargin: -5
            anchors.bottom: menuWidget.bottom
            anchors.bottomMargin: -4
            anchors.horizontalCenter: barCol.horizontalCenter
            width: 30
            color: Theme.backgroundAlt
            radius: Theme.radius8
            z: -1
        }

        PowerWidget {
            id: powerWidget
            anchors.bottom: barCol.bottom
            anchors.bottomMargin: 30
            anchors.horizontalCenter: barCol.horizontalCenter
        }

        Item {
            id: taskAnchor
            anchors.right: barCol.right
            anchors.verticalCenter: taskWidget.verticalCenter
            width: 1
            height: 1
        }

        Item {
            id: calendarAnchor
            anchors.right: barCol.right
            anchors.verticalCenter: clock.verticalCenter
            width: 1
            height: 1
        }

        Item {
            id: trayAnchor
            anchors.right: barCol.right
            anchors.verticalCenter: trayWidget.verticalCenter
            width: 1
            height: 1
        }

        Item {
            id: volumeAnchor
            anchors.right: barCol.right
            anchors.verticalCenter: volumeWidget.verticalCenter
            width: 1
            height: 1
        }

        Item {
            id: latencyAnchor
            anchors.right: barCol.right
            anchors.verticalCenter: latencyWidget.verticalCenter
            width: 1
            height: 1
        }

        Item {
            id: wallpaperAnchor
            anchors.right: barCol.right
            anchors.verticalCenter: wallpaperWidget.verticalCenter
            width: 1
            height: 1
        }

        Item {
            id: menuAnchor
            anchors.right: barCol.right
            anchors.verticalCenter: menuWidget.verticalCenter
            width: 1
            height: 1
        }

        Item {
            id: powerAnchor
            anchors.right: barCol.right
            anchors.verticalCenter: powerWidget.verticalCenter
            width: 1
            height: 1
        }

        Item {
            id: bluetoothAnchor
            anchors.right: barCol.right
            anchors.verticalCenter: bluetoothWidget.verticalCenter
            width: 1
            height: 1
        }

        Item {
            id: internetAnchor
            anchors.right: barCol.right
            anchors.verticalCenter: internetWidget.verticalCenter
            width: 1
            height: 1
        }

        Item {
            id: printerAnchor
            anchors.right: barCol.right
            anchors.verticalCenter: printerWidget.verticalCenter
            width: 1
            height: 1
        }

        Item {
            id: colorEditorAnchor
            anchors.right: barCol.right
            anchors.verticalCenter: colorEditorWidget.verticalCenter
            width: 1
            height: 1
        }

        Item {
            id: fileAnchor
            anchors.right: barCol.right
            anchors.verticalCenter: fileWidget.verticalCenter
            width: 1
            height: 1
        }

        Item {
            id: serviceAnchor
            anchors.right: barCol.right
            anchors.verticalCenter: serviceWidget.verticalCenter
            width: 1
            height: 1
        }

        Item {
            id: streamAnchor
            anchors.right: barCol.right
            anchors.verticalCenter: streamWidget.verticalCenter
            width: 1
            height: 1
        }

        Item {
            id: updateAnchor
            anchors.right: barCol.right
            anchors.verticalCenter: updateWidget.verticalCenter
            width: 1
            height: 1
        }
    }

    PopupShell {
        id: calendarPopup
        sheetSource: "CalendarSheet.qml"
        open: clock.calendarOpen
        anchorItem: calendarAnchor
        onRequestClose: clock.calendarOpen = false
        onOpenChanged: { if (open) closeOtherPopups([0, 2]) }
    }

    PopupShell {
        id: trayPopup
        sheetSource: "TraySheet.qml"
        // El tray subio ~400px al entrar al grupo y su panel se mide hacia
        // arriba desde el ancla, asi que sin offset se iria a y<0. Con -40
        // queda alineado con latencia y servicios y no toca el borde
        // superior ni con una sola ventana abierta. El panel es una lista, asi
        // que crece con las apps abiertas; si llega a tapar el borde superior
        // lo resuelve el clampeo de PopupShell.
        reposTopOffset: -40
        open: trayWidget.trayOpen
        anchorItem: trayAnchor
        onRequestClose: trayWidget.trayOpen = false
        onOpenChanged: { if (open) closeOtherPopups([1, 2]) }
    }

    PopupShell {
        id: taskPopup
        sheetSource: "TaskSheet.qml"
        open: taskWidget.overflowOpen
        anchorItem: taskAnchor
        onRequestClose: taskWidget.overflowOpen = false
        onOpenChanged: { if (open) closeOtherPopups([2]) }
    }

        PopupShell {
            id: volumePopup
            sheetSource: "VolumeSheet.qml"
            reposTopOffset: -60
            open: volumeWidget.volumeOpen
            anchorItem: volumeAnchor
        onRequestClose: volumeWidget.volumeOpen = false
        onOpenChanged: { if (open) closeOtherPopups([2, 3]) }
    }

      PopupShell {
          id: latencyPopup
          sheetSource: "LatencySheet.qml"
          // El widget ahora cuelga de taskWidget, asi que el ancla sube y baja
          // con su alto. La hoja mide 379 de implicitHeight, y con -60 el
          // panel se iria a y~-150. Con +40 queda entre y~-53 y y~85, o sea
          // fuera de pantalla con pocas ventanas; PopupShell ahora clampea
          // contra los bordes, pero +120 lo deja en pantalla sin clampear.
          reposTopOffset: 120
          open: latencyWidget.latencyOpen
          anchorItem: latencyAnchor
          onRequestClose: latencyWidget.latencyOpen = false
          onOpenChanged: { if (open) closeOtherPopups([2, 4]) }
      }

    PopupShell {
        id: wallpaperPopup
        sheetSource: "WallpaperSheet.qml"
        open: wallpaperWidget.wallpaperOpen
        anchorItem: wallpaperAnchor
        onRequestClose: wallpaperWidget.wallpaperOpen = false
        onOpenChanged: {
            if (open) {
                closeOtherPopups([2, 5, 6])
                if (wallpaperPopup.sheetItem)
                    wallpaperPopup.sheetItem.panel.refreshWallpapers()
            }
        }
    }

    PopupShell {
        id: menuPopup
        sheetSource: "MenuSheet.qml"
        reposTopOffset: -90
        open: menuWidget.menuOpen
        anchorItem: menuAnchor
        onRequestClose: menuWidget.closeMenu()
        onSheetItemChanged: {
            if (sheetItem)
                sheetItem.placeRequested.connect(openNewWindow)
        }
        onOpenChanged: { if (open) closeOtherPopups([2, 6]) }
    }

    PopupShell {
        id: powerPopup
        sheetSource: "PowerSheet.qml"
        extra: 8
        extraHeightFactor: 0
        open: powerWidget.powerOpen
        anchorItem: powerAnchor
        onRequestClose: powerWidget.powerOpen = false
        onOpenChanged: { if (open) closeOtherPopups([2, 7]) }
    }

    PopupShell {
        id: bluetoothPopup
        sheetSource: "BluetoothSheet.qml"
        open: bluetoothWidget.bluetoothOpen
        anchorItem: bluetoothAnchor
        onRequestClose: bluetoothWidget.bluetoothOpen = false
        onOpenChanged: { if (open) closeOtherPopups([8]) }
    }

    PopupShell {
        id: internetPopup
        sheetSource: "InternetSheet.qml"
        open: internetWidget.internetOpen
        anchorItem: internetAnchor
        onRequestClose: internetWidget.internetOpen = false
        onOpenChanged: { if (open) closeOtherPopups([9]) }
    }

    PopupShell {
        id: printerPopup
        sheetSource: "PrinterSheet.qml"
        open: printerWidget.printerOpen
        anchorItem: printerAnchor
        onRequestClose: printerWidget.printerOpen = false
        onOpenChanged: {
            if (open) {
                closeOtherPopups([10])
                if (printerPopup.sheetItem)
                    printerPopup.sheetItem.panel.refreshPrinters()
            }
        }
    }

        PopupShell {
            id: colorEditorPopup
            sheetSource: "ColorEditorSheet.qml"
            reposTopOffset: -30
            open: colorEditorWidget.colorEditorOpen
            anchorItem: colorEditorAnchor
            onRequestClose: colorEditorWidget.colorEditorOpen = false
            onOpenChanged: { if (open) closeOtherPopups([11]) }
        }

      PopupShell {
          id: servicePopup
          sheetSource: "ServiceSheet.qml"
          // El widget ahora cuelga de taskWidget, cuyo alto va de ~63px con 1
          // ventana a ~201px con 5, asi que el ancla sube y baja unos 140px.
          // PopupShell posiciona con anchor.y - implicitHeight/2 +
          // reposTopOffset, sin clamping, asi que el offset tiene que servir
          // para toda esa rango: la hoja mide 680 (implicitHeight 740 con el
          // margen) y con +200 el panel se iria a y~-11 fuera de pantalla.
          // Con +260 queda entre y=26 y y=164, siempre dentro.
          reposTopOffset: 260
          open: serviceWidget.serviceOpen
          anchorItem: serviceAnchor
          onRequestClose: serviceWidget.serviceOpen = false
          onOpenChanged: { if (open) closeOtherPopups([13]) }
      }

      PopupShell {
          id: streamPopup
          sheetSource: "StreamSheet.qml"
          // La hoja es corta (340x240, implicitHeight 300 con el margen de
          // PopupShell), asi que con offset 0 el panel va de y~26 con 1 ventana
          // abierta a y~164 con 5: siempre en pantalla. El clampeo de
          // PopupShell cubre cualquier caso borde.
          reposTopOffset: 0
          open: streamWidget.streamOpen
          anchorItem: streamAnchor
          onRequestClose: streamWidget.streamOpen = false
          // 14 es el indice de streamWidget en el mapa de closeOtherPopups.
          onOpenChanged: { if (open) closeOtherPopups([14]) }
      }

      PopupShell {
          id: updatePopup
        sheetSource: "UpdateSheet.qml"
        open: updateWidget.updateOpen
        anchorItem: updateAnchor
        onRequestClose: updateWidget.updateOpen = false
        onOpenChanged: { if (open) closeOtherPopups([2, 12]) }
    }

    FileFloatingWindow {
        id: fileFloatingWindow
        visible: fileWidget.fileOpen
        onRequestClose: fileWidget.fileOpen = false
        Component.onCompleted: {
            fileFloatingWindow.filePanelObj.newWindowRequested.connect(openNewWindow)
        }
    }

    function openNewWindow(path) {
        var component = Qt.createComponent("FileFloatingWindow.qml")
        var win = component.createObject(null, {
            implicitWidth: fileFloatingWindow.implicitWidth,
            implicitHeight: fileFloatingWindow.implicitHeight
        })
        win.filePanelObj.navigateTo(path)
        win.filePanelObj.newWindowRequested.connect(openNewWindow)
        win.visible = true
        win.requestClose.connect(function(){ win.destroy() })
    }
}
