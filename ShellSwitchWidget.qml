import QtQuick
import Quickshell
import "."

Item {
    id: root
    width: 30
    height: 30

    Text {
        anchors.centerIn: parent
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize16
        color: switchMouse.containsMouse ? Theme.accentBlueBright : Theme.accentBlue
        text: "⇄"
    }

    MouseArea {
        id: switchMouse
        anchors.fill: parent
        anchors.margins: -6
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: Quickshell.execDetached([
            "bash", "/home/aaronfailer/.local/bin/qs-switch", "nueva-era"
        ])
    }
}
