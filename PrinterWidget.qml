import QtQuick
import Quickshell
import Quickshell.Io
import "."

Item {
    id: root
    property bool printerOpen: false
    property bool hasPrinters: false
    width: 30
    height: 30

    // `lpstat -p | grep -c ' enabled '` solo dice que la COLA esta habilitada,
    // no que la impresora este conectada: con la HP desenchufada CUPS la sigue
    // mostrando como "idle/enabled" y el icono quedaba activo. El script
    // compara la URI de `lpstat -v` con los dispositivos reales de `lpinfo -v`.
    Process {
        id: countReader
        command: ["/home/aaronfailer/.config/quickshell/scripts/printer-status.sh", "/tmp/qs_printer_count.txt"]
        running: true
        onExited: countFile.reload()
    }

    FileView {
        id: countFile
        path: "/tmp/qs_printer_count.txt"
        onTextChanged: {
            const n = parseInt(countFile.text().trim(), 10)
            root.hasPrinters = !isNaN(n) && n > 0
        }
    }

    Timer {
        interval: 5000
        running: true
        repeat: true
        onTriggered: countReader.running = true
    }

    Text {
        anchors.centerIn: parent
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize16
        color: root.printerOpen ? Theme.iconWidgetOpen : (root.hasPrinters ? Theme.iconWidget : Theme.textMuted)
        text: "\uF02F"
    }

    MouseArea {
        anchors.fill: parent
        anchors.margins: -6
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.printerOpen = !root.printerOpen
    }
}
