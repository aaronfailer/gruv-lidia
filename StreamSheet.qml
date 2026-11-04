import QtQuick
import "."

Item {
    id: sheet
    readonly property int sheetWidth: 340
    readonly property int lipHeight: 0
    readonly property int bodyHeight: 240
    readonly property int bottomRadius: 16
    readonly property int flare: 15
    signal requestClose()

    width: sheetWidth
    height: bodyHeight

    SheetCanvas {
        sheetWidth: sheet.sheetWidth
        bodyHeight: sheet.bodyHeight
        bottomRadius: sheet.bottomRadius
        flare: sheet.flare
    }

    StreamPanel {
        id: panel
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: sheet.bodyHeight
        onRequestClose: sheet.requestClose()
    }
}
