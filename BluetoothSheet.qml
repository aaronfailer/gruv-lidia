import QtQuick

Item {
    id: sheet
    readonly property int sheetWidth: 260
    readonly property int lipHeight: 0
    readonly property int bottomRadius: 16
    readonly property int flare: 15
    // El panel mide lo que mide su contenido (con tope), asi el selector de
    // salida no queda cortado por el borde inferior de la hoja.
    readonly property int bodyHeight: btPanel.implicitHeight
    width: sheetWidth
    height: bodyHeight

    SheetCanvas { sheetWidth: sheet.sheetWidth; bodyHeight: sheet.bodyHeight; bottomRadius: sheet.bottomRadius; flare: sheet.flare }

    BluetoothPanel {
        id: btPanel
        width: sheet.sheetWidth
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
    }
}
