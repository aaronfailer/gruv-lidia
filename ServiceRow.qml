import QtQuick
import "."

Item {
    id: row
    required property var unit
    property bool selected: false
    // Proporcion del maximo de la lista, 0..1. Lo calcula el panel.
    property real barFrac: 0

    signal picked(var unit)

    width: 100
    height: 48

    // Los delegates de encabezado instancian esta fila con unit === null.
    // Se resuelve una vez para no repetir los guards en cada binding.
    readonly property var u: unit

    // Que se muestra a la derecha depende del chip activo. Se lee tick para
    // que la binding se refresque cada segundo sin reconstruir la lista: si
    // dependiera solo de u, el texto se congelaria en el primer valor.
    readonly property string metric: {
        ServiceStore.tick
        if (u === null) return "-"
        if (ServiceStore.sortKey === "ram")
            return ServiceStore.fmtBytes(u.ramBytes, u.ramOk)
        if (ServiceStore.sortKey === "cpu")
            return ServiceStore.fmtPct(u.cpuPct, u.cpuPct >= 0)
        if (ServiceStore.sortKey === "gpu")
            return ServiceStore.gpuLabel(u)
        if (ServiceStore.sortKey === "disk")
            return ServiceStore.fmtRate(u.diskBps, u.diskOk && u.diskBps >= 0)
        if (ServiceStore.sortKey === "net")
            return ServiceStore.fmtRate(u.netRxBps + u.netTxBps, u.netOk)
        // Sin ordenar: los dos recursos que se muestrean cada 1s.
        return ServiceStore.fmtPct(u.cpuPct, u.cpuPct >= 0)
                + "  " + ServiceStore.fmtBytes(u.ramBytes, u.ramOk)
    }

    readonly property string sub: {
        ServiceStore.tick
        if (u === null) return ""
        if (ServiceStore.sortKey === "ram")
            return ServiceStore.fmtPct(u.cpuPct, u.cpuPct >= 0) + " cpu"
        if (ServiceStore.sortKey === "cpu")
            return ServiceStore.fmtBytes(u.ramBytes, u.ramOk) + " ram"
        if (ServiceStore.sortKey === "gpu") {
            if (u.gpuVram >= 0) return u.gpuVram + "M vram"
            // "sin gpu" sonaba a fallo de deteccion. La GPU esta simplemente
            // quieta: casi ningun servicio la toca, y cuando se ordena por
            // GPU la columna queda llena de esta etiqueta.
            if (u.gpuAct === 0) return "inactivo"
            return u.gpuAct + "% gpu"
        }
        if (ServiceStore.sortKey === "disk")
            return ServiceStore.ownerLabel(u)
        if (ServiceStore.sortKey === "net") {
            // "sin ipaccounting" llenaba media lista de jerga. Y decir
            // "-0 B/s" en las unidades de sistema que todavia no tienen dos
            // muestras miente, porque no es cero: es que falta medir. El pie
            // del panel explica que el contador no existe en ambito de usuario.
            if (!u.netOk) return "sin dato"
            return ServiceStore.fmtRate(u.netRxBps, true) + " bajando"
        }
        return ServiceStore.ownerLabel(u)
    }

    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: 2
        anchors.rightMargin: 2
        radius: Theme.radius6
        color: row.selected ? Theme.surfaceHover : (hover.hovered ? Theme.surface : "transparent")
    }

    Rectangle {
        id: bar
        width: 3
        height: parent.height - 14
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: 4
        radius: 1.5
        color: ServiceStore.riskColor(ServiceStore.riskOf(row.u))
    }

    Column {
        anchors.left: bar.right
        anchors.leftMargin: 8
        anchors.right: stats.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Text {
            width: parent.width
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize12
            color: Theme.textPrimary
            text: (row.u ? row.u.name : "")
            elide: Text.ElideRight
        }

        Text {
            width: parent.width
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize10
            color: Theme.textDim
            text: (row.u ? (row.u.description !== "" ? row.u.description : row.u.name) : "")
            elide: Text.ElideRight
        }
    }

    Column {
        id: stats
        anchors.right: parent.right
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2
        width: 104

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignRight
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize10
            color: ServiceStore.sortKey === "none"
                  ? (ServiceStore.ownerPkg(row.u) !== "" ? Theme.accentBlueBright : Theme.textMuted)
                  : Theme.textPrimary
            text: row.metric
            elide: Text.ElideLeft
        }

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignRight
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize9
            color: Theme.textDim
            text: row.sub
            elide: Text.ElideLeft
        }
    }

    // Barra proporcional al maximo de la lista: da una lectura instantanea de
    // quien domina el recurso sin tener que comparar numeros.
    Rectangle {
        visible: ServiceStore.sortKey !== "none" && row.u !== null
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 3
        anchors.left: bar.right
        anchors.leftMargin: 8
        anchors.right: parent.right
        anchors.rightMargin: 8
        height: 2
        color: "transparent"

        Rectangle {
            height: parent.height
            width: parent.width * Math.max(0, Math.min(1, row.barFrac))
            radius: 1
            color: Theme.accentBlueBright
            opacity: 0.55
        }
    }

    HoverHandler {
        id: hover
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: if (row.u) row.picked(row.u)
    }
}
