import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import "."

Item {
    id: root
    width: 30
    implicitHeight: root.windows.length > 0 ? col.implicitHeight + 8 : 120

    property bool overflowOpen: false
    property var windows: []

    function refresh() {
        taskFetcher.running = true
    }

    // hyprctl responde antes de que Hyprland termine de mover la ventana a la
    // special workspace; un segundo refresh corto evita que el icono quede
    // con el estado viejo hasta el timer de 2 s.
    function refreshAfterAction() {
        refresh()
        actionRefresh.restart()
    }

    function resolveIcon(cls) {
        if (!cls) return ""
        var entry = DesktopEntries.heuristicLookup(cls)
        if (entry && entry.icon) return entry.icon
        var stripped = cls.replace(/\.exe$/i, "")
        if (stripped !== cls) {
            entry = DesktopEntries.heuristicLookup(stripped)
            if (entry && entry.icon) return entry.icon
            var winename = "wine-" + stripped.toLowerCase()
            entry = DesktopEntries.heuristicLookup(winename)
            if (entry && entry.icon) return entry.icon
        }
        return cls
    }

    function parseTasks(text) {
        if (!text || text.trim() === "") {
            root.windows = []
            return
        }

        let parsed
        try {
            parsed = JSON.parse(text.trim())
        } catch(e) {
            root.windows = []
            return
        }
        if (!Array.isArray(parsed)) {
            root.windows = []
            return
        }

        const ws = Hyprland.focusedWorkspace
        const wid = ws ? ws.id : null
        const result = []
        for (let i = 0; i < parsed.length; i++) {
            const c = parsed[i]
            if (!c || !c.mapped) continue
            // Las ventanas minimizadas viven en special:minimized, que en
            // hyprctl clients no trae workspace.id. Por eso hay que incluirlas
            // por tag/nombre antes de comparar el workspace enfocado.
            if (TaskActions.isMinimized(c)) {
                result.push(c)
                continue
            }
            const cWid = c.workspace ? c.workspace.id : null
            if (cWid !== null && (wid === null || cWid === wid)) {
                result.push(c)
            }
        }
        root.windows = result
    }

    Component.onCompleted: refresh()

    Connections {
        target: Hyprland
        function onActiveToplevelChanged() { refresh() }
        function onFocusedWorkspaceChanged() { refresh() }
        // Antes un pipeline bash→socat escribia /tmp/qs_hypr_events.tmp y un
        // FileView lo leia. Al recargar Quickshell el bash quedaba huerfano y
        // se acumulaban decenas de socat. El evento crudo de Quickshell evita
        // subprocesses y no deja nada colgado.
        function onRawEvent(event) {
            switch (event.name) {
                case "window":
                case "movewindow":
                case "workspace":
                case "focusedmon":
                    refresh()
                    break
            }
        }
    }

    Timer {
        id: refreshTimer
        interval: 2000
        running: true
        repeat: true
        onTriggered: refresh()
    }

    Timer {
        id: actionRefresh
        interval: 150
        onTriggered: root.refresh()
    }

    Process {
        id: taskFetcher
        command: ["sh", "-c", "hyprctl clients -j"]
        stdout: StdioCollector {
            id: collector
            waitForEnd: true
        }
        onExited: {
            const text = collector.data.toString()
            if (text) parseTasks(text)
        }
    }

    // El contour propio se elimino: TaskWidget ahora vive dentro del grupo
    // de procesos+latencia+servicios de LeftBar, que ya aporta el fondo. Con
    // este Rectangle quedaria un rectangulo redondeado anidado dentro del otro.

    Item {
        id: emptyState
        visible: root.windows.length === 0
        anchors.fill: parent

        Text {
            anchors.centerIn: parent
            text: "\uFAA8"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize16
            color: Theme.border
        }
    }

    Column {
        id: col
        visible: root.windows.length > 0
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 6
        width: parent.width
        spacing: 4

        Repeater {
            model: {
                const list = root.windows
                const sliced = list.slice(0, 5)
                return sliced.reverse()
            }

            delegate: TaskItem {
                required property var modelData
                client: modelData
                clientIcon: root.resolveIcon(modelData.initialClass || modelData.class || "")
                onTaskChanged: root.refreshAfterAction()
            }
        }

        Text {
            visible: root.windows.length > 5
            anchors.horizontalCenter: parent.horizontalCenter
            text: "\u25B4"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize10
            color: Theme.textSecondary

            MouseArea {
                anchors.fill: parent
                anchors.margins: -4
                cursorShape: Qt.PointingHandCursor
                onClicked: root.overflowOpen = !root.overflowOpen
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "\uEE80"
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize14
            color: Theme.iconWidget
            opacity: Theme.opacityMedium
        }
    }
}
