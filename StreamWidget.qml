import QtQuick
import Quickshell
import "."

Item {
    id: root
    property bool streamOpen: false
    width: 30
    height: 30

    // Mismo contrato que ServiceWidget: el store solo sondea con el popup
    // abierto. Al abrir se refresca, porque el estado pudo cambiar afuera
    // (otra terminal, un reboot, el boton del panel de servicios).
    onStreamOpenChanged: {
        StreamStore.active = streamOpen
        if (streamOpen) StreamStore.refresh()
    }

    // Una sola lectura al arrancar para que el color del icono arranque real.
    // active tambien, por las dudas: si quickshell recarga con el popup ya
    // abierto, onStreamOpenChanged no se dispara (no hubo cambio) y el store
    // quedaria muestreando nada.
    Component.onCompleted: {
        StreamStore.active = streamOpen
        StreamStore.refresh()
    }

    // 󰄘 (nf-md-cast). El color es el estado, como en LatencyWidget: azul con
    // los dos activos, amarillo a medias, apagado si no hay nada corriendo.
    Text {
        anchors.centerIn: parent
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize14
        color: {
            if (root.streamOpen) return Theme.iconWidgetOpen
            if (StreamStore.on) return Theme.accentBlueBright
            if (StreamStore.sunshineOn || StreamStore.tailscaleOn) return Theme.accentYellow
            return Theme.textMuted
        }
        text: "󰄘"
    }

    MouseArea {
        anchors.fill: parent
        anchors.margins: -6
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.streamOpen = !root.streamOpen
    }
}
