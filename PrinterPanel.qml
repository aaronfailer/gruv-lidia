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

    property bool maintStarting: false
    readonly property bool maintBusy: maintProcess.running || maintStarting
    property string maintTask: ""
    property string maintStatus: ""
    property bool maintError: false
    property bool unclogChoiceVisible: false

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

    Process {
        id: maintProcess
        running: false
        command: ["true"]
        stdout: SplitParser {
            onRead: function(line) { panel.handleMaintLine(line) }
        }
        stderr: StdioCollector {
            id: maintErrorCollector
            waitForEnd: true
        }
        onStarted: panel.maintStarting = false
        onExited: (exitCode) => panel.finishMaintenance(exitCode)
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

    function sendNotification(summary, body) {
        Quickshell.execDetached(["notify-send", "-a", "Impresora", summary, body])
    }

    function handleMaintLine(line) {
        const sep = line.indexOf("|")
        if (sep < 0) return
        const kind = line.substring(0, sep)
        const text = line.substring(sep + 1)
        if (kind === "STEP") {
            panel.maintStatus = text
            panel.maintError = false
        } else if (kind === "WAIT") {
            panel.maintStatus = text
            panel.maintError = false
            sendNotification("Impresora", text)
        } else if (kind === "DONE") {
            panel.maintStatus = text
            panel.maintError = false
        } else if (kind === "ERROR") {
            panel.maintStatus = text
            panel.maintError = true
        }
    }

    function startMaintenance(task, mode) {
        if (panel.maintBusy) return
        const script = Quickshell.env("HOME") + "/.config/quickshell/scripts/printer-maintenance.py"
        panel.maintTask = task
        panel.maintError = false
        panel.unclogChoiceVisible = false
        panel.maintStarting = true
        if (task === "align") {
            panel.maintStatus = "Preparando alineación…"
            maintProcess.command = ["python3", script, "align"]
        } else {
            panel.maintStatus = mode === "hard" ? "Destapado intenso en curso…" : "Destapado suave en curso…"
            maintProcess.command = ["python3", script, "unclog", "--mode", mode]
        }
        sendNotification("Impresora", panel.maintStatus)
        maintProcess.running = true
    }

    function finishMaintenance(exitCode) {
        const task = panel.maintTask
        panel.maintStarting = false
        panel.maintTask = ""
        if (exitCode === 0) {
            if (panel.maintStatus === "") panel.maintStatus = "Tarea completada."
            sendNotification(task === "align" ? "Alineación completada" : "Destapado completado", panel.maintStatus)
        } else {
            if (!panel.maintError) {
                const err = maintErrorCollector.data.toString().trim()
                if (err !== "") panel.maintStatus = err.split("\n").filter(function(l) { return l.trim() !== "" }).pop()
                else if (panel.maintStatus === "") panel.maintStatus = "La tarea falló. Revisá el log."
            }
            panel.maintError = true
            sendNotification(task === "align" ? "Alineación falló" : "Destapado falló", panel.maintStatus)
        }
        listReader.running = true
        defaultReader.running = true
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

            Row {
                width: parent.width
                spacing: 10

                Rectangle {
                    id: alignBtn
                    width: (parent.width - parent.spacing) / 2
                    height: 30
                    radius: Theme.radius6
                    opacity: panel.maintBusy ? 0.45 : 1
                    color: alignHover.containsMouse && !panel.maintBusy ? Theme.surfaceHover : "transparent"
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
                            text: "\uF037"
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize11
                            color: Theme.textPrimary
                            text: "Alinear"
                        }
                    }

                    MouseArea {
                        id: alignHover
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !panel.maintBusy
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.startMaintenance("align", "")
                    }
                }

                Rectangle {
                    id: unclogBtn
                    width: (parent.width - parent.spacing) / 2
                    height: 30
                    radius: Theme.radius6
                    opacity: panel.maintBusy ? 0.45 : 1
                    color: unclogHover.containsMouse && !panel.maintBusy ? Theme.surfaceHover : "transparent"
                    border.color: panel.unclogChoiceVisible ? Theme.accentYellow : Theme.border
                    border.width: 1

                    Row {
                        anchors.centerIn: parent
                        spacing: 6
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize10
                            color: panel.unclogChoiceVisible ? Theme.accentYellow : Theme.textPrimary
                            text: "\uF043"
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize11
                            color: panel.unclogChoiceVisible ? Theme.accentYellow : Theme.textPrimary
                            text: "Destapar"
                        }
                    }

                    MouseArea {
                        id: unclogHover
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !panel.maintBusy
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.unclogChoiceVisible = !panel.unclogChoiceVisible
                    }
                }
            }

            Row {
                id: unclogChoice
                width: parent.width
                spacing: 8
                visible: panel.unclogChoiceVisible && !panel.maintBusy

                Rectangle {
                    id: softBtn
                    width: (parent.width - parent.spacing * 2 - 26) / 2
                    height: 28
                    radius: Theme.radius6
                    color: softHover.containsMouse ? Theme.surfaceHover : "transparent"
                    border.color: Theme.border
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize10
                        color: Theme.textPrimary
                        text: "Suave"
                    }

                    MouseArea {
                        id: softHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.startMaintenance("unclog", "soft")
                    }
                }

                Rectangle {
                    id: hardBtn
                    width: (parent.width - parent.spacing * 2 - 26) / 2
                    height: 28
                    radius: Theme.radius6
                    color: hardHover.containsMouse ? Theme.surfaceHover : "transparent"
                    border.color: Theme.accentRedBright
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize10
                        color: Theme.accentRedBright
                        text: "Intenso"
                    }

                    MouseArea {
                        id: hardHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.startMaintenance("unclog", "hard")
                    }
                }

                Rectangle {
                    width: 26
                    height: 28
                    radius: Theme.radius6
                    color: cancelHover.containsMouse ? Theme.surfaceHover : "transparent"
                    border.color: Theme.border
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize10
                        color: Theme.textMuted
                        text: "\u2715"
                    }

                    MouseArea {
                        id: cancelHover
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.unclogChoiceVisible = false
                    }
                }
            }

            Text {
                visible: panel.unclogChoiceVisible && !panel.maintBusy
                width: parent.width
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize9
                color: Theme.accentYellow
                wrapMode: Text.WordWrap
                text: "Suave: limpieza + cebado (niveles 1 y 2). Intenso: agrega wipe & spit y 2 purgas; usa bastante tinta."
            }

            Text {
                visible: panel.maintStatus !== ""
                width: parent.width
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize9
                color: panel.maintError ? Theme.accentRedBright : (panel.maintBusy ? Theme.accentYellow : Theme.textSecondary)
                wrapMode: Text.WordWrap
                text: (panel.maintBusy ? "\uF017 " : (panel.maintError ? "\uF00D " : "\uF00C ")) + panel.maintStatus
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