import QtQuick
import "."

// Una tecla del teclado en pantalla.
//
// No usa TextInput ni Keys: todo el input entra por MouseArea para que el
// popup pueda ser no-focusable y el foco de teclado se quede en la ventana
// donde el usuario esta escribiendo.
Item {
    id: root

    property string label: ""
    property bool active: false
    property bool smallLabel: false
    property bool repeatable: false

    // Escala del teclado: la tecla ajusta radio, tipografia y padding para
    // acompanar el tamano del panel sin que el texto se vea borroso.
    property real scaleFactor: 1.0
    readonly property real sf: Math.max(0.5, Math.min(2.2, scaleFactor))

    signal triggered()

    readonly property bool hovered: mouse.containsMouse
    readonly property bool down: mouse.pressed

    Rectangle {
        anchors.fill: parent
        radius: Math.max(2, Math.round(Theme.radius6 * root.sf))
        color: root.active
            ? Theme.accent
            : (root.down || root.hovered ? Theme.surfaceHover : Theme.surface)
        border.width: 1
        border.color: root.active ? Theme.accent : Theme.border

        Behavior on color {
            ColorAnimation { duration: 70 }
        }
    }

    Text {
        anchors.centerIn: parent
        width: parent.width - Math.max(2, Math.round(6 * root.sf))
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        font.family: Theme.fontFamily
        font.pixelSize: Math.max(6, Math.round((root.smallLabel || root.label.length > 2
            ? Theme.fontSize9
            : (root.label.length > 1 ? Theme.fontSize10 : Theme.fontSize12)) * root.sf))
        font.weight: Theme.fontWeightMedium
        color: root.active ? Theme.background : Theme.textPrimary
        text: root.label
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: {
            root.triggered()
            if (root.repeatable) repeatDelay.start()
        }
        onReleased: {
            repeatDelay.stop()
            repeatTimer.stop()
        }
        onCanceled: {
            repeatDelay.stop()
            repeatTimer.stop()
        }
    }

    // Auto-repeat solo para Backspace y flechas. El primer disparo ya ocurrio
    // en onPressed; estos timers agregan la repeticion al mantener apretado.
    Timer {
        id: repeatDelay
        interval: 400
        repeat: false
        onTriggered: repeatTimer.start()
    }

    Timer {
        id: repeatTimer
        interval: 55
        repeat: true
        onTriggered: root.triggered()
    }
}
