import QtQuick
import Quickshell
import "."

Item {
    id: root
    property bool serviceOpen: false
    width: 30
    height: 30

    // El store es un singleton que nace al cargar la config, asi que el unico
    // momento de decidir si se muestrea es aca. Con el panel cerrado los tres
    // timers quedan detenidos y no se lanza ni un proceso.
    onServiceOpenChanged: ServiceStore.active = serviceOpen
    Component.onCompleted: ServiceStore.active = serviceOpen

    // 󰀄 (microchip) para los recursos RAM/CPU/GPU. Los procesos los cuenta
    // D-Bus aunque la tarea pida leer cgroups a mano.
    Text {
        anchors.centerIn: parent
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize14
        color: root.serviceOpen ? Theme.iconWidgetOpen : Theme.iconWidget
        text: "󰀄"
    }

    MouseArea {
        anchors.fill: parent
        anchors.margins: -6
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.serviceOpen = !root.serviceOpen
    }
}
