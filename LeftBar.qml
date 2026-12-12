import Quickshell
import QtQuick
import "."

PanelWindow {
    id: panel
    // Sin foco de teclado a proposito: hacer clic en la barra o en el icono del
    // teclado no debe sacarle el foco al campo de texto de la ventana de atras
    // (wtype escribe en la superficie que tiene el foco de teclado). Los clics
    // del mouse siguen funcionando normalmente.
    focusable: false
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
    property alias keyboardOpen: keyboardWidget.keyboardOpen
    onFileOpenChanged: { if (fileOpen) closeOtherPopups([]) }
    implicitWidth: barWidth
    property int borderTopInset: 0
    property int borderBottomInset: 0

    // El hueco del borde ya no se calcula aca: cada PopupShell publica su
    // geometria real (incluida la animacion) y PopupStore la concentra.
    // Aca solo hace falta un tick para repintar el Canvas cuando cambia.
    property int _repaintTick: 0

    Component.onCompleted: PopupStore.barEdge = panel.barWidth
    Connections {
        target: PopupStore
        function onGapsChanged() { panel._repaintTick++ }
    }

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
            var regions = PopupStore.gaps || []

            ctx.strokeStyle = Theme.border
            ctx.lineWidth = 2
            ctx.beginPath()

            if (regions.length === 0) {
                ctx.moveTo(w, borderTopInset)
                ctx.lineTo(w, h - borderBottomInset)
            } else {
                var sorted = regions.slice().sort(function(a, b) { return a.start - b.start })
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

            // PopupStore ya entrega los rangos fusionados y ordenados.
            ctx.fillStyle = Theme.background
            for (var r = 0; r < regions.length; r++) {
                var sr = regions[r]
                ctx.fillRect(w - 1, sr.start - 1, 2, sr.end - sr.start + 2)
            }
        }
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

        // Iconos de aplicaciones en segundo plano (SNI), justo debajo del
        // widget de procesos. El listado completo sigue en TraySheet para las
        // apps sin SNI. Al estar dentro de la cadena del grupo superior, el
        // contorno toolGroupBg los incluye y no hace falta un chip propio.
        TrayIcons {
            id: trayIcons
            anchors.top: taskWidget.bottom
            anchors.topMargin: trayIcons.count > 0 ? iconSpacing : 0
            anchors.horizontalCenter: barCol.horizontalCenter
            // El grupo superior no debe llegar al grupo de abajo (volumeWidget
            // es su primera pieza, anclada desde el fondo). Medimos el hueco
            // libre restando las alturas fijas del resto del grupo y sus
            // espaciados; asi el count baja en vez de solapar si falta sitio.
            availableHeight: Math.max(0, (volumeWidget.y || 0) - taskWidget.y
                                      - taskWidget.height
                                      - latencyWidget.height
                                      - serviceWidget.height
                                      - streamWidget.height
                                      - keyboardWidget.height
                                      - trayWidget.height
                                      - recordIndicator.height
                                      - iconSpacing * 7)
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
            anchors.top: trayIcons.bottom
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

        // Teclado en pantalla. Va entre el toggle de transmision y el tray: es
        // el lugar que eligio el usuario, y el popup queda comodo para usar con
        // Moonlight (solo mouse) sin tapar la parte de arriba de la barra.
        KeyboardWidget {
            id: keyboardWidget
            anchors.top: streamWidget.bottom
            anchors.topMargin: iconSpacing
            anchors.horizontalCenter: barCol.horizontalCenter
        }

        // El tray va al final del grupo. Antes era la cabeza de la cadena de
        // abajo, y salio de ahi: el resto de la cadena cuelga hacia abajo desde
        // power, asi que ningun otro widget se movio.
        TrayWidget {
            id: trayWidget
            anchors.top: keyboardWidget.bottom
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
            anchors.bottom: shellSwitchWidget.top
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

        ShellSwitchWidget {
            id: shellSwitchWidget
            anchors.bottom: powerWidget.top
            anchors.bottomMargin: iconSpacing
            anchors.horizontalCenter: barCol.horizontalCenter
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
            id: keyboardAnchor
            anchors.right: barCol.right
            anchors.verticalCenter: keyboardWidget.verticalCenter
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
        // Igual que el teclado: no se cierra por hover. Se queda abierto hasta
        // que se vuelve a tocar su icono (o hasta que otro popup lo cierre).
        closeDelay: 0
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
          id: keyboardPopup
          sheetSource: "KeyboardSheet.qml"
          // takeFocus:false mantiene el foco de teclado en la ventana donde el
          // usuario esta escribiendo. closeDelay:0 desactiva el cierre por
          // hover: el teclado solo se cierra con su icono o cuando aparece un
          // fullscreen (lo maneja KeyboardWidget). Sin eso, mover el mouse
          // fuera de la hoja lo cerraria a los 300 ms.
          takeFocus: false
          closeDelay: 0
          // Se mueve arrastrando el circulo de la esquina superior izquierda y
          // se redimensiona con el de la inferior derecha. La posicion y el
          // tamano se recuerdan durante la sesion.
          draggable: true
          resizable: true
          // La ventana coincide exactamente con el rectangulo del teclado:
          // ya no hay flare ni margen transparente alrededor.
          extra: 0
          extraHeightFactor: 0
          depthAnimation: true
          reposTopOffset: 0
          open: keyboardWidget.keyboardOpen
          anchorItem: keyboardAnchor
          onRequestClose: keyboardWidget.keyboardOpen = false
          // A proposito NO llama a closeOtherPopups: el teclado convive con
          // las demas hojas, y ninguna de ellas lo cierra a el.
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
