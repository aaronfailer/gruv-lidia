import QtQuick
import Quickshell
import "."

Item {
    id: panel

    signal requestClose()

    property bool searchActive: false
    property var rows: []
    property bool confirming: false
    property bool hovering: false
    // Cada cuantos ticks se reordena. 1s de CPU fluctua tanto que ordenar en
    // cada tick haria las filas saltar sin que se pueda clickear nada.
    property int resortIn: 0
    readonly property int resortEvery: 3
    property real sortMax: 1
    // Que chip sin dato toco el usuario. Va aparte de sortKey porque al tocar
    // DISCO o RED no se ordena, asi que sortKey vuelve a "none" y el aviso
    // tendria que apoyarse en otra cosa para no desaparecer al instante.
    property string showBlock: ""
    // Firma del orden y el filtro actuales. Si no cambian, no se toca el modelo:
    // los valores igual se refrescan solos por las bindings, que leen tick.
    property string lastOrder: ""

    readonly property var selectedUnit: ServiceStore.selected !== "" ? ServiceStore.byKey(ServiceStore.selected) : null

    function forceSearchFocus() {
        searchInput.forceActiveFocus()
    }

    function matches(u, q) {
        if (q === "") return true
        if (u.name.toLowerCase().indexOf(q) >= 0) return true
        if (u.description.toLowerCase().indexOf(q) >= 0) return true
        const p = ServiceStore.ownerPkg(u)
        if (p !== "" && p.toLowerCase().indexOf(q) >= 0) return true
        return false
    }

    function chipLabel(k) {
        if (k === "ram") return "RAM"
        if (k === "cpu") return "CPU"
        if (k === "gpu") return "GPU"
        if (k === "disk") return "DISCO"
        if (k === "net") return "RED"
        return k
    }

    // Suma sobre los servicios. Es el total DE SYSTEMD, no el de la maquina:
    // el navegador y la IA no son servicios y se listan aparte en el pie.
    function totalOf(k) {
        let sum = 0
        let any = false
        const us = ServiceStore.units
        for (let i = 0; i < us.length; i++) {
            const u = us[i]
            if (k === "ram" && u.ramOk) { sum += u.ramBytes; any = true }
            if (k === "cpu" && u.cpuPct >= 0) { sum += u.cpuPct; any = true }
            if (k === "gpu" && u.gpuAct > 0) { sum += u.gpuAct; any = true }
            if (k === "disk" && u.diskOk && u.diskBps >= 0) { sum += u.diskBps; any = true }
            if (k === "net" && u.netOk) { sum += u.netRxBps + u.netTxBps; any = true }
        }
        if (!any) return ""
        if (k === "ram") return ServiceStore.fmtBytes(sum, true)
        if (k === "disk" || k === "net") return ServiceStore.fmtRate(sum, true)
        return Math.round(sum) + "%"
    }

    function rebuild() {
        const q = searchInput.text.toLowerCase().trim()
        const k = ServiceStore.sortKey
        const sorted = ServiceStore.sortAvailable(k)

        let list = []
        let sys = []
        let usr = []
        for (let i = 0; i < ServiceStore.units.length; i++) {
            const u = ServiceStore.units[i]
            if (!matches(u, q)) continue
            if (u.scope === "system") sys.push(u)
            else usr.push(u)
        }

        if (sorted) {
            // Mayor primero, con desempate alfabetico. Sin el desempate, dos
            // servicios con el mismo valor se intercambian de lugar cada tick y
            // la lista parece temblar.
            const cmp = function (a, b) {
                const va = ServiceStore.sortValue(a)
                const vb = ServiceStore.sortValue(b)
                if (va === vb) return a.name < b.name ? -1 : (a.name > b.name ? 1 : 0)
                return vb - va
            }
            sys.sort(cmp)
            usr.sort(cmp)
        }

        // Maximo de la lista, para escalar las barras de cada fila.
        let mx = 0
        for (let i = 0; i < sys.length; i++) {
            const v = ServiceStore.sortValue(sys[i])
            if (v > mx) mx = v
        }
        for (let i = 0; i < usr.length; i++) {
            const v = ServiceStore.sortValue(usr[i])
            if (v > mx) mx = v
        }
        panel.sortMax = mx > 0 ? mx : 1

        const out = []
        if (sys.length > 0) {
            out.push({ type: "header", label: sorted ? "Sistema, de mas a menos" : "Sistema", count: sys.length })
            for (let i = 0; i < sys.length; i++) out.push({ type: "unit", unit: sys[i] })
        }
        if (usr.length > 0) {
            out.push({ type: "header", label: sorted ? "Sesion, de mas a menos" : "Sesion de usuario", count: usr.length })
            for (let i = 0; i < usr.length; i++) out.push({ type: "unit", unit: usr[i] })
        }

        // Reconstruir el modelo de un ListView es caro: se destruyen y
        // recrean los 44 delegates. Como el 90% de los ticks el orden NO cambia
        // (los valores fluctuan un poco pero el ranking se mantiene), se
        // compara la firma y se sale temprano. Los numeros de cada fila se
        // refrescan igual, porque sus bindings leen ServiceStore.tick y no
        // dependen del modelo.
        // sortMax NO va en la firma a proposito: cambia en casi cada tick y
        // estropearia la comparacion. Las barras se refrescan igual porque
        // barFrac depende de sortMax y de tick, no del modelo.
        const sig = q + "|" + k + "|"
                    + sys.map(u => u.name).join(",")
                    + "|" + usr.map(u => u.name).join(",")
        if (sig === panel.lastOrder) return
        panel.lastOrder = sig
        panel.rows = out
    }

    // Reordena a ritmo lento y nunca con el mouse encima de la lista.
    function maybeResort() {
        if (ServiceStore.sortKey === "none") return
        if (!ServiceStore.sortAvailable(ServiceStore.sortKey)) return
        if (panel.hovering) return
        panel.resortIn++
        if (panel.resortIn < panel.resortEvery) return
        panel.resortIn = 0
        const y = list.contentY
        panel.rebuild()
        list.contentY = y
    }

    function pickSort(k) {
        const turningOff = ServiceStore.sortKey === k
        ServiceStore.sortKey = turningOff ? "none" : k
        // DISCO y RED se pueden ordenar, pero conviene decir de donde sale el
        // dato cuando alguien toca esos chips.
        panel.showBlock = (!turningOff && (k === "disk" || k === "net")) ? k : ""
        panel.resortIn = 0
        panel.rebuild()
    }

    // Toggle: el mismo servicio otra vez cierra el detalle. Antes siempre se
    // reasignaba la misma clave, que es un no-op, asi que el panel no se
    // cerraba nunca. "" es lo que ServicePanel lee como "nada seleccionado",
    // asi que alcanza con vaciarlo.
    function select(u) {
        const mismo = u.key === ServiceStore.selected
        panel.confirming = false
        ServiceStore.selected = mismo ? "" : u.key
    }

    Component.onCompleted: rebuild()

    Connections {
        target: ServiceStore
        function onUnitsChanged() { panel.rebuild() }
        function onTickChanged() { panel.maybeResort() }
        function onSortKeyChanged() { panel.rebuild() }
    }

    Column {
        id: head
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 14
        spacing: 8

        Row {
            width: parent.width
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize13
                font.weight: Theme.fontWeightDemiBold
                color: Theme.textPrimary
                text: "Servicios"
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize10
                color: Theme.textDim
                text: ServiceStore.sysCount + " sistema  " + ServiceStore.usrCount + " sesion"
            }
        }

        // Chips de recurso. El click ordena por ese recurso; click de nuevo
        // en el mismo lo desactiva. Los cinco se miden; al tocar DISCO o RED
        // ademas se explica de donde sale ese numero.
        Row {
            width: parent.width
            spacing: 5

            Repeater {
                model: ServiceStore.sortKeys
                delegate: Rectangle {
                    id: chip
                    required property string modelData
                    readonly property bool avail: ServiceStore.sortAvailable(modelData)
                    readonly property bool on: ServiceStore.sortKey === modelData
                    readonly property string tot: panel.totalOf(modelData)
                    width: chipLabel.implicitWidth + 16
                    height: 24
                    radius: Theme.radius6
                    color: on ? Theme.surfaceHover : (chipHover.hovered ? Theme.surface : "transparent")
                    border.color: on ? Theme.accent : (avail ? Theme.border : Theme.textDisabled)
                    border.width: 1

                    Text {
                        id: chipLabel
                        anchors.centerIn: parent
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize9
                        font.weight: chip.on ? Theme.fontWeightDemiBold : Font.Normal
                        color: chip.avail ? (chip.on ? Theme.textPrimary : Theme.textSecondary) : Theme.textDisabled
                        text: panel.chipLabel(chip.modelData)
                              + (chip.tot !== "" ? "  " + chip.tot : "")
                    }

                    HoverHandler { id: chipHover }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.pickSort(chip.modelData)
                    }
                }
            }
        }

        // Al tocar DISCO o RED aparece el motivo, que es mas util que un chip
        // que no hace nada.
        Text {
            width: parent.width
            visible: panel.showBlock !== ""
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize9
            color: Theme.accentYellow
            wrapMode: Text.WordWrap
            maximumLineCount: 4
            elide: Text.ElideRight
            text: ServiceStore.blockUnavailable(panel.showBlock)
        }

        // Cadencia de cada fuente. Sin esto, GPU y red parecen congelados al
        // lado de RAM/CPU, que cambian cada segundo.
        Text {
            width: parent.width
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize9
            color: Theme.textMuted
            elide: Text.ElideRight
            text: {
                ServiceStore.tick
                return "muestras: RAM/CPU/disco " + ServiceStore.ageOf(ServiceStore.lastSample)
                     + "   GPU " + ServiceStore.ageOf(ServiceStore.lastGpuSample)
                     + "   red " + ServiceStore.ageOf(ServiceStore.lastNetSample)
            }
        }

        Rectangle {
            width: parent.width
            height: 28
            radius: Theme.radius8
            color: searchInput.activeFocus ? Theme.surfaceHover : Theme.surface
            border.color: searchInput.activeFocus ? Theme.accent : Theme.border
            border.width: 1

            TextInput {
                id: searchInput
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                verticalAlignment: Text.AlignVCenter
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize11
                color: Theme.textPrimary
                cursorVisible: activeFocus
                onTextChanged: panel.rebuild()
                Keys.onEscapePressed: {
                    searchInput.text = ""
                    searchInput.focus = false
                }
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 10
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize11
                color: Theme.textDim
                text: "Buscar servicio, funcion o paquete..."
                visible: searchInput.text === "" && !searchInput.activeFocus
            }
        }
    }

    ListView {
        id: list
        anchors.top: head.bottom
        anchors.topMargin: 6
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: foot.top
        anchors.margins: 8
        clip: true
        model: panel.rows
        spacing: 1
        boundsBehavior: Flickable.StopAtBounds

        HoverHandler {
            // Mientras el mouse esta arriba no se reordena: con valores de CPU
            // moviendose cada segundo, clickear una fila que se mueve es
            // imposible.
            onHoveredChanged: panel.hovering = hovered
        }

        delegate: Item {
            required property var modelData
            width: list.width
            height: modelData.type === "header" ? 24 : 48

            Text {
                visible: modelData.type === "header"
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 6
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize10
                font.weight: Theme.fontWeightDemiBold
                color: Theme.textMuted
                text: modelData.type === "header"
                      ? modelData.label.toUpperCase() + "  (" + modelData.count + ")"
                      : ""
            }

            ServiceRow {
                visible: modelData.type === "unit"
                anchors.fill: parent
                unit: modelData.type === "unit" ? modelData.unit : null
                selected: modelData.type === "unit" && modelData.unit.key === ServiceStore.selected
                barFrac: {
                    ServiceStore.tick
                    if (modelData.type !== "unit") return 0
                    const v = ServiceStore.sortValue(modelData.unit)
                    return v <= 0 ? 0 : v / panel.sortMax
                }
                onPicked: function(u) { panel.select(u) }
            }
        }
    }

    // Pie: los procesos que NO son servicios. Sin esto el ranking de RAM de
    // servicios seria cierto pero engañoso, porque en esta maquina lo que mas
    // RAM come no son servicios.
    Rectangle {
        id: foot
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: detail.top
        anchors.margins: 8
        height: visible ? 34 : 0
        visible: ServiceStore.loose.length > 0
        radius: Theme.radius6
        color: Theme.backgroundAlt
        border.color: Theme.border
        border.width: 1

        Column {
            anchors.fill: parent
            anchors.margins: 6
            spacing: 1

            Text {
                width: parent.width
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize9
                color: Theme.textMuted
                text: "FUERA DE SYSTEMD (no son servicios)"
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize9
                color: Theme.textDim
                text: {
                    ServiceStore.tick
                    const parts = []
                    for (let i = 0; i < ServiceStore.loose.length; i++) {
                        const p = ServiceStore.loose[i]
                        parts.push(p.comm + " " + ServiceStore.fmtBytes(p.rss * 1024, true))
                    }
                    return parts.join("   ")
                }
                elide: Text.ElideRight
            }

            // Alcance de la red. Sin esto, ordenar por RED muestra media lista
            // de apps en "-" y parece un fallo del panel cuando en realidad es
            // que el contador de systemd no existe en el ambito de usuario.
            Text {
                width: parent.width
                visible: ServiceStore.sortKey === "net"
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize9
                color: Theme.textMuted
                text: "RED: solo unidades de sistema. En las de usuario el contador de systemd no existe (si, el trafico se ve en el total del sistema)"
                elide: Text.ElideRight
            }
        }
    }

    Text {
        anchors.centerIn: list
        visible: panel.rows.length === 0
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize11
        color: Theme.textDim
        text: ServiceStore.ready ? "Sin coincidencias" : "Leyendo systemd..."
    }

    Rectangle {
        id: detail
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 8
        height: panel.selectedUnit !== null ? (ServiceStore.actionVisible ? 250 : 218) : 0
        visible: panel.selectedUnit !== null
        radius: Theme.radius8
        color: Theme.backgroundAlt
        border.color: Theme.border
        border.width: 1
        clip: true

        readonly property var u: panel.selectedUnit
        readonly property int risk: u !== null ? ServiceStore.riskOf(u) : 2
        // La tendencia sigue al chip activo; sin chip se muestra CPU, que es
        // la unica fuente ademas de RAM que se actualiza cada segundo.
        readonly property string sparkMetric: ServiceStore.sortKey === "none" ? "cpu" : ServiceStore.sortKey
        readonly property real sparkScale: ServiceStore.sortKey === "none" ? 100 : panel.sortMax
        readonly property string sparkCadence: detail.sparkMetric === "gpu" ? "3s"
                                             : (detail.sparkMetric === "net" ? "5s" : "1s")

        Column {
            anchors.fill: parent
            anchors.margins: 10
            spacing: 3

            Row {
                width: parent.width
                spacing: 6

                Rectangle {
                    width: 3
                    height: 12
                    anchors.verticalCenter: parent.verticalCenter
                    radius: 1.5
                    color: ServiceStore.riskColor(detail.risk)
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize12
                    color: Theme.textPrimary
                    text: detail.u !== null ? detail.u.name : ""
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize9
                    font.weight: Theme.fontWeightDemiBold
                    color: ServiceStore.riskColor(detail.risk)
                    text: detail.u !== null ? ServiceStore.riskLabel(detail.risk) : ""
                }
            }

            Text {
                width: parent.width
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize10
                color: Theme.textSecondary
                text: detail.u !== null ? detail.u.description : ""
                elide: Text.ElideRight
                maximumLineCount: 2
                wrapMode: Text.WordWrap
            }

            // Los cinco recursos del servicio, siempre los cinco, para que el
            // detalle sea la referencia y no dependa del chip activo.
            Text {
                width: parent.width
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize10
                color: Theme.textDim
                text: {
                    ServiceStore.tick
                    if (detail.u === null) return ""
                    return "ram " + ServiceStore.fmtBytes(detail.u.ramBytes, detail.u.ramOk)
                         + "   cpu " + ServiceStore.fmtPct(detail.u.cpuPct, detail.u.cpuPct >= 0)
                         + "   gpu " + ServiceStore.gpuLabel(detail.u)
                         + "   disco " + ServiceStore.fmtRate(detail.u.diskBps, detail.u.diskOk && detail.u.diskBps >= 0)
                         + "   red " + (detail.u.netOk
                                        ? ServiceStore.fmtRate(detail.u.netRxBps, true) + " / "
                                          + ServiceStore.fmtRate(detail.u.netTxBps, true)
                                        : "-")
                }
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize9
                color: Theme.textDim
                text: detail.u !== null
                      ? "tendencia " + panel.chipLabel(detail.sparkMetric)
                        + " (" + ServiceStore.sparkMax + " muestras, 1 cada "
                        + detail.sparkCadence + ")"
                      : ""
            }

            Row {
                width: parent.width
                height: 22
                spacing: 2
                visible: detail.u !== null

                Repeater {
                    model: ServiceStore.sparkMax
                    delegate: Rectangle {
                        width: 4
                        height: 22
                        color: "transparent"
                        radius: 1

                        Rectangle {
                            anchors.bottom: parent.bottom
                            anchors.left: parent.left
                            anchors.right: parent.right
                            radius: 1
                            color: Theme.accentBlueBright
                            opacity: 0.8
                            height: {
                                ServiceStore.tick
                                return Math.max(1, parent.height
                                    * ServiceStore.sparkFrac(
                                        detail.u ? detail.u.key : "",
                                        detail.sparkMetric,
                                        detail.sparkScale,
                                        index))
                            }
                        }
                    }
                }
            }

            Text {
                width: parent.width
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize10
                color: Theme.textDim
                text: detail.u !== null
                      ? "dueño: " + ServiceStore.ownerLabel(detail.u)
                        + "  (" + ServiceStore.ownerKind(detail.u) + ")"
                      : ""
                elide: Text.ElideRight
            }

            Text {
                width: parent.width
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSize10
                color: detail.risk === 0 ? Theme.accentRedBright : Theme.textSecondary
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
                text: detail.u !== null ? ServiceStore.reasonOf(detail.u) : ""
            }

            Item { width: 1; height: 1 }

            Row {
                width: parent.width
                spacing: 6

                Rectangle {
                    id: actBtn
                    readonly property bool ready: ServiceStore.canStop(detail.u)
                    width: actLabel.implicitWidth + 20
                    height: 24
                    radius: Theme.radius6
                    color: !actBtn.ready ? "transparent"
                         : (panel.confirming ? Theme.accentRed : Theme.surfaceHover)
                    border.color: !actBtn.ready ? Theme.textDisabled
                                : (panel.confirming ? Theme.accentRed : Theme.border)
                    border.width: 1

                    Text {
                        id: actLabel
                        anchors.centerIn: parent
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize10
                        color: !actBtn.ready ? Theme.textDisabled
                             : (panel.confirming ? Theme.textPrimary : Theme.textSecondary)
                        // El sufijo avisa de que aparecera el dialogo de polkit.
                        text: actBtn.ready
                              ? (panel.confirming ? "confirmar?"
                                 : ("detener" + (detail.u.scope === "system" ? " (root)" : "")))
                              : ServiceStore.blockReason(detail.u)
                    }

                    MouseArea {
                        anchors.fill: parent
                        enabled: actBtn.ready
                        cursorShape: actBtn.ready ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (panel.confirming) {
                                ServiceStore.stopUnit(detail.u)
                                panel.confirming = false
                            } else {
                                panel.confirming = true
                                confirmTimer.restart()
                            }
                        }
                    }
                }

                Text {
                    width: parent.width - actBtn.width - 6
                    anchors.verticalCenter: parent.verticalCenter
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize9
                    color: Theme.textMuted
                    elide: Text.ElideRight
                    maximumLineCount: 2
                    wrapMode: Text.WordWrap
                    text: actBtn.ready ? ServiceStore.consequenceOf(detail.u) : ""
                }
            }

            Row {
                width: parent.width
                spacing: 6
                visible: ServiceStore.actionVisible

                Rectangle {
                    width: 3
                    height: 12
                    anchors.verticalCenter: parent.verticalCenter
                    radius: 1.5
                    color: ServiceStore.actionOk ? Theme.accentBlueBright : Theme.accentRedBright
                }

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize10
                    color: ServiceStore.actionOk ? Theme.textSecondary : Theme.accentRedBright
                    text: ServiceStore.actionUnit + ": " + ServiceStore.actionMsg
                    elide: Text.ElideRight
                    width: parent.width - (undoBtn.visible ? undoBtn.width + 8 : 0) - 9
                }

                Rectangle {
                    id: undoBtn
                    visible: ServiceStore.actionUndoable
                    width: undoLabel.implicitWidth + 14
                    height: 20
                    radius: Theme.radius6
                    color: hover2.hovered ? Theme.surfaceHover : "transparent"
                    border.color: Theme.border
                    border.width: 1

                    Text {
                        id: undoLabel
                        anchors.centerIn: parent
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSize9
                        color: Theme.textSecondary
                        text: "revertir"
                    }

                    HoverHandler { id: hover2 }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            ServiceStore.startUnit(ServiceStore.actionKey)
                            ServiceStore.actionVisible = false
                        }
                    }
                }
            }
        }
    }

    Timer {
        id: confirmTimer
        interval: 4000
        repeat: false
        onTriggered: panel.confirming = false
    }
}
