import QtQuick
import Quickshell
import Quickshell.Io
import "."

Item {
    id: root
    property bool latencyOpen: false
    property int quantum: 128
    width: 30
    height: 30

    Process {
        id: qReader
        command: ["bash", "-c", Quickshell.env("HOME") + "/.config/quickshell/scripts/lowlatency-quantum.sh get > /tmp/qs_latency.txt 2>/dev/null"]
        running: true
        onExited: qFile.reload()
    }

    FileView {
        id: qFile
        path: "/tmp/qs_latency.txt"
        onTextChanged: {
            const text = qFile.text()
            if (!text || text.trim() === "") return
            const n = parseInt(text.trim(), 10)
            if (!isNaN(n) && n > 0) root.quantum = n
        }
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: qReader.running = true
    }

    // El color es el estado: rojo en 32/64 (inestable), normal en 128 (medido
    // limpio), apagado de 256 para arriba (suena bien pero se nota la latencia).
    Text {
        anchors.centerIn: parent
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize14
        color: root.latencyOpen ? Theme.iconWidgetOpen : (root.quantum <= 64 ? Theme.accentRedBright : (root.quantum <= 128 ? Theme.iconWidget : Theme.textMuted))
        text: "󰓅"
    }

    MouseArea {
        anchors.fill: parent
        anchors.margins: -6
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.latencyOpen = !root.latencyOpen
    }
}
