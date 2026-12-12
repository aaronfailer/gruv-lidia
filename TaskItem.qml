import QtQuick
import Quickshell
import Quickshell.Hyprland
import "."

Item {
    id: item
    property var client: null
    property string clientIcon: ""

    readonly property string clientAddress: client && client.address
        ? String(client.address).replace(/^0x/, "") : ""
    readonly property string clientClass: client
        ? (client.initialClass || client.class || "") : ""
    readonly property bool isMinimized: TaskActions.isMinimized(client)
    property bool _toggling: false

    signal taskChanged()

    width: 26
    height: 26

    readonly property bool isFocused: {
        const fc = Hyprland.activeToplevel
        return fc ? fc.address === clientAddress : false
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius6
        color: hoverHandler.hovered ? Theme.surfaceHover : "transparent"
        border.color: isFocused ? Theme.iconWidget : "transparent"
        border.width: isFocused ? 1 : 0
    }

    Image {
        anchors.centerIn: parent
        width: 18
        height: 18
        source: clientIcon ? "image://icon/" + clientIcon : "image://icon/" + clientClass
        fillMode: Image.PreserveAspectFit
        smooth: true
        opacity: isMinimized ? Theme.opacityDisabled : (isFocused ? 1.0 : Theme.opacityDim)
    }

    HoverHandler {
        id: hoverHandler
    }

    // Evita un doble toggle mientras hyprctl/hyprland aun no actualizaron el
    // estado de la ventana (window.tag es un toggle, no un "set").
    Timer {
        id: clickGuard
        interval: 350
        onTriggered: item._toggling = false
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            if (!item.client || item._toggling) return
            item._toggling = true
            clickGuard.start()
            TaskActions.toggle(item.client)
            item.taskChanged()
        }
    }
}
