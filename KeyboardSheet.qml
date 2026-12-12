import QtQuick
import "."

Item {
    id: sheet

    // Factor de escala del teclado. PopupShell lo maneja desde el handle de la
    // esquina inferior derecha y lo inyecta aca. Todo el contenido recalcula
    // sus medidas a partir de el, asi el texto queda nitido en vez de
    // estirarse con un transform.
    property real scaleFactor: 1.0

    readonly property int baseWidth: 680
    // 334 y no 320: la franja inferior extra le da lugar al circulo de resize
    // para que no se coma la esquina de la flecha derecha.
    readonly property int baseHeight: 334

    readonly property int sheetWidth: Math.round(baseWidth * scaleFactor)
    // El teclado no dibuja SheetCanvas: es una pieza flotante completa, sin
    // flare hacia la barra. PopupStore necesita saberlo para no agrandar el
    // hueco del borde 15 px por lado.
    readonly property int flare: 0
    readonly property int lipHeight: 0
    readonly property int bodyHeight: Math.round(baseHeight * scaleFactor)
    readonly property int cornerRadius: Math.round(16 * Math.max(0.6, scaleFactor))
    readonly property int borderWidth: Math.max(1, Math.round(scaleFactor))

    width: sheetWidth
    height: bodyHeight

    // Rectangulo con las cuatro puntas redondeadas y un borde visible. Ya no
    // hay flare hacia la barra: el teclado es una pieza flotante completa.
    Rectangle {
        anchors.fill: parent
        radius: sheet.cornerRadius
        color: Theme.background
        border.width: sheet.borderWidth
        border.color: Theme.borderFocus
        antialiasing: true
    }

    KeyboardPanel {
        anchors.fill: parent
        scaleFactor: sheet.scaleFactor
    }
}
