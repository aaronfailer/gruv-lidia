import QtQuick
import Quickshell.Hyprland
import "."

// Icono del teclado en pantalla.
//
// El estado vive aca y no en el panel para que la regla de fullscreen siga
// activa aunque el popup todavia no se haya abierto nunca.
Item {
    id: root

    property bool keyboardOpen: false

    width: 30
    height: 30

    // Al cerrar no dejamos modificadores de un solo uso ni una tilde a medio
    // componer. Caps y la capa 123 se conservan porque se ven en el panel.
    onKeyboardOpenChanged: {
        // Arranca/detiene el helper uinput junto con el popup: no vale
        // pena tener el python vivo en todo el boot si no se uso.
        KeyboardStore.active = keyboardOpen
        if (!keyboardOpen) {
            KeyboardStore.consumeOneShot()
            KeyboardStore.clearPending()
        }
    }

    Text {
        anchors.centerIn: parent
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize14
        color: root.keyboardOpen ? Theme.iconWidgetOpen : Theme.iconWidget
        text: "󰌌"
    }

    MouseArea {
        anchors.fill: parent
        anchors.margins: -6
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.keyboardOpen = !root.keyboardOpen
    }

    // Unica excepcion a la persistencia estricta: si algo entra en pantalla
    // completa, el teclado se cierra para no quedar atrapado detras de la
    // ventana. No se reabre solo cuando el fullscreen termina.
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "fullscreen" && event.data !== "0")
                root.keyboardOpen = false
        }
    }
}
