import QtQuick

Item {
    id: sheet
    readonly property int sheetWidth: 260
    readonly property int lipHeight: 0
    readonly property int bodyHeight: latencyPanel.implicitHeight
    readonly property int bottomRadius: 16
    readonly property int flare: 15
    property real deploy: 1
    width: sheetWidth
    height: bodyHeight

    // Lo inyecta PopupShell con un binding a su `open` en cuanto carga la hoja
    // (ver onItemChanged en PopupShell.qml). Es el flag real de "popup
    // abierto", cerrado o abierto.
    //
    // No se puede usar `visible` para esto: en una Window la visibilidad NO se
    // propaga a los items hijos, de modo que todo lo que esta dentro de la hoja
    // tiene visible == true siempre, abra o no el popup. Por eso el Timer de la
    // sonda queda atado a `abierto` y no a `visible`.
    property bool abierto: false

    SheetCanvas { sheetWidth: sheet.sheetWidth; bodyHeight: sheet.bodyHeight; bottomRadius: sheet.bottomRadius; flare: sheet.flare }

    LatencyPanel {
        id: latencyPanel
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        abierto: sheet.abierto
    }
}
