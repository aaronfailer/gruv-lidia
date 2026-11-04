import QtQuick
import Quickshell
import Quickshell.Io
import "."

Item {
    id: panel
    readonly property int panelWidth: 300
    readonly property int panelHeight: 320
    width: panelWidth
    implicitHeight: contentColumn.implicitHeight + 28

    signal requestClose()

    property var printers: []
    property string defaultPrinter: ""

    Process {
        id: listReader
        command: ["bash", "-c", "LC_ALL=C lpstat -p 2>/dev/null > /tmp/qs_printers.txt"]
        running: true
        onExited: listFile.reload()
    }

    FileView {
        id: listFile
        path: "/tmp/qs_printers.txt"
        onTextChanged: panel.refreshPrinters()
    }

    Process {
        id: defaultReader
        command: ["bash", "-c", "LC_ALL=C lpstat -d 2>/dev/null > /tmp/qs_printer_default.txt"]
        running: true
        onExited: defaultFile.reload()
    }

    FileView {
        id: defaultFile
        path: "/tmp/qs_printer_default.txt"
        onTextChanged: {
            const text = defaultFile.text()
            const colon = text.indexOf(":")
            panel.defaultPrinter = (colon >= 0) ? text.substr(colon + 1).trim() : ""
        }
    }

    Process {
        id: setDefaultProcess
        property string printerName: ""
        command: ["lpadmin", "-d", printerName]
        onExited: {
            listReader.running = true
            defaultReader.running = true
        }
    }

    Timer {
        interval: 5000
        running: true
        repeat: true
        onTriggered: {
            listReader.running = true
            defaultReader.running = true
        }
    }

    function refreshPrinters() {
        const text = listFile.text()
        const lines = text.trim().split("\n")
        const result = []
        for (let i = 0; i < lines.length; i++) {
            const m = lines[i].match(/^printer (\S+) is (.*)$/)
            if (m) {
                result.push({ name: m[1], enabled: /\benabled\b/.test(m[2]), status: /\bdisabled\b/.test(m[2]) ? "Inactiva" : "Activa" })
            }
        }
        panel.printers = result
    }

    function chooseDefault(name) {
        setDefaultProcess.printerName = name
        setDefaultProcess.running = true
    }

    function launchPrintSettings() {
        Quickshell.execDetached(["system-config-printer"])
        panel.requestClose()
    }

    function openScanner() {
        Quickshell.execDetached(["simple-scan"])
        panel.requestClose()
    }

    function launchInstaller() {
        Quickshell.execDetached(["kitty", "--class", "printer-setup", "--title", "Instalador de impresora", "--hold", "-e", "bash", Quickshell.env("HOME") + "/.config/quickshell/scripts/printer-install.sh"])
        panel.requestClose()
    }

    Flickable {
        anchors.fill: parent
        anchors.margins: 14
        contentHeight: contentColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: contentColumn
            width: parent.width
            spacing: 10

            Text {
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize11
                color: Theme.textMuted
                text: "\uF02F Impresoras"
            }

            Column {
                width: parent.width
                spacing: 4

                Repeater {
                    model: panel.printers

                    delegate: Item {
                        required property var modelData
                        width: parent.width
                        height: 28

                        Rectangle {
                            anchors.fill: parent
                            radius: Theme.radius4
                            color: rowHover.hovered ? Theme.surfaceHover : "transparent"
                            border.color: hoveredDefault || modelData.name === panel.defaultPrinter ? Theme.accent : "transparent"
                            border.width: 1
                            property bool hoveredDefault: rowHover.hovered && modelData.name === panel.defaultPrinter
                        }

                        HoverHandler { id: rowHover }

                        Row {
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 8
                            anchors.right: statusText.left
                            anchors.rightMargin: 6
                            spacing: 6

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize10
                                color: modelData.name === panel.defaultPrinter ? Theme.accent : Theme.textDim
                                text: modelData.name === panel.defaultPrinter ? "\u2713" : "\u25CB"
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSize10
                                color: modelData.name === panel.defaultPrinter ? Theme.accent : Theme.textSecondary
                                text: modelData.name
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            id: statusText
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize9
                            color: modelData.enabled ? Theme.textDim : Theme.accentRed
                            text: modelData.status
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: panel.chooseDefault(modelData.name)
                        }
                    }
                }

                Text {
                    visible: panel.printers.length === 0
                    width: parent.width
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize10
                    color: Theme.border
                    text: "No hay impresoras"
                    horizontalAlignment: Text.AlignHCenter
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Theme.surface
            }

            Row {
                width: parent.width
                spacing: 10

                Rectangle {
                    id: printBtn
                    width: (parent.width - parent.spacing) / 2
                    height: 30
                    radius: Theme.radius6
                    color: printBtnHover.containsMouse ? Theme.surfaceHover : "transparent"
                    border.color: Theme.border
                    border.width: 1

                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize10
                            color: Theme.textPrimary
                            text: "\uF02F"
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize11
                            color: Theme.textPrimary
                            text: "Imprimir"
                        }
                    }

                    MouseArea {
                        id: printBtnHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.launchPrintSettings()
                    }
                }

                Rectangle {
                    id: scanBtn
                    width: (parent.width - parent.spacing) / 2
                    height: 30
                    radius: Theme.radius6
                    color: scanBtnHover.containsMouse ? Theme.surfaceHover : "transparent"
                    border.color: Theme.border
                    border.width: 1

                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize10
                            color: Theme.textPrimary
                            text: "\uF1C0"
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize11
                            color: Theme.textPrimary
                            text: "Escanear"
                        }
                    }

                    MouseArea {
                        id: scanBtnHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.openScanner()
                    }
                }
            }

            Rectangle {
                id: installBtn
                width: parent.width
                height: 30
                radius: Theme.radius6
                color: installHover.containsMouse ? Theme.surfaceHover : "transparent"
                border.color: Theme.border
                border.width: 1

                Row {
                    anchors.centerIn: parent
                    spacing: 6
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize10
                        color: Theme.textPrimary
                        text: "\uF085"
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize11
                        color: Theme.textPrimary
                        text: "Instalar impresora"
                    }
                }

                MouseArea {
                    id: installHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: panel.launchInstaller()
                }
            }

            Rectangle {
                width: parent.width
                height: 24
                radius: Theme.radius4
                color: configHover.containsMouse ? Theme.surfaceHover : "transparent"
                border.color: Theme.border
                border.width: 1
                visible: panel.printers.length === 0

                Text {
                    anchors.centerIn: parent
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize11
                    color: Theme.textPrimary
                    text: "Configurar impresora"
                }

                MouseArea {
                    id: configHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: panel.launchPrintSettings()
                }
            }
        }
    }
}