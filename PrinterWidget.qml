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

    Process {
        id: countReader
        command: ["bash", "-c", "LC_ALL=C lpstat -p 2>/dev/null | grep -c ' enabled ' > /tmp/qs_printer_count.txt || echo 0 > /tmp/qs_printer_count.txt"]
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
