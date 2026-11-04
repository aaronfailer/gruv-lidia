import QtQuick
import "."

Item {
    id: panel
    readonly property int panelWidth: 340
    readonly property int panelHeight: 240
    width: panelWidth
    implicitHeight: panelHeight

    signal requestClose()

    // Mismos semaforos que ServiceStore: azul lo que esta bien, amarillo lo
    // dudoso, rojo el problema, apagado el que no esta.
    readonly property color onColor: Theme.accentBlueBright
    readonly property color warnColor: Theme.accentYellow
    readonly property color offColor: Theme.textMuted
    readonly property color badColor: Theme.accentRedBright

    readonly property color stateColor: {
        if (StreamStore.busy) return warnColor
        if (StreamStore.error !== "") return badColor
        if (StreamStore.on) return onColor
        if (StreamStore.sunshineOn || StreamStore.tailscaleOn) return warnColor
        return offColor
    }

    // Apagar es destructivo (rojo, igual que "Apagar" en PowerPanel); encender
    // es el camino seguro.
    readonly property color mainColor: StreamStore.on ? badColor : onColor
    readonly property string mainLabel: {
        if (StreamStore.busy) return "Procesando…"
        if (StreamStore.confirming) return "Confirmar desactivación"
        return StreamStore.on ? "Desactivar todo" : "Activar todo"
    }

    function tint(hex, a) {
        const s = String(hex)
        return Qt.rgba(parseInt(s.slice(1, 3), 16) / 255,
                       parseInt(s.slice(3, 5), 16) / 255,
                       parseInt(s.slice(5, 7), 16) / 255, a)
    }

    Column {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        anchors.topMargin: 14
        spacing: 8

        // Estado grande: "Activados" / "Desactivados" / el fallo concreto.
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize16
            font.weight: Theme.fontWeightDemiBold
            color: panel.stateColor
            text: StreamStore.statusLabel
        }

        Repeater {
            model: [
                { name: "Sunshine", kind: "sun" },
                { name: "Tailscale", kind: "ts" }
            ]

            delegate: Item {
                id: row
                required property var modelData

                readonly property bool isOn: modelData.kind === "sun"
                    ? StreamStore.sunshineOn : StreamStore.tailscaleOn
                readonly property string value: modelData.kind === "sun"
                    ? (StreamStore.sunshineOn ? "activo" : "detenido")
                    : (StreamStore.tailscaleOn ? "conectado · " + StreamStore.tailIp : "desconectado")

                width: parent.width
                height: 22

                Rectangle {
                    id: dot
                    width: 8
                    height: 8
                    radius: 4
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    color: row.isOn ? panel.onColor : panel.offColor
                }

                Text {
                    anchors.left: dot.right
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize12
                    color: Theme.textPrimary
                    text: row.modelData.name
                }

                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize10
                    color: row.isOn ? Theme.textSecondary : Theme.textDim
                    text: row.value
                    elide: Text.ElideLeft
                }
            }
        }

        // Guardia anti-lockout: se muestra mientras haya algo que te depender
        // de la PC, y el boton no apaga hasta el segundo click.
        Text {
            visible: StreamStore.needsConfirm && !StreamStore.busy && StreamStore.error === ""
            width: parent.width
            wrapMode: Text.WordWrap
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize10
            color: Theme.accentRedBright
            text: "⚠ " + StreamStore.confirmHint
        }

        Row {
            width: parent.width
            height: 40
            spacing: 8

            Rectangle {
                id: cancelBtn
                visible: StreamStore.confirming
                width: StreamStore.confirming ? Math.round((parent.width - 8) * 0.42) : 0
                height: 40
                radius: Theme.radius8
                color: cancelHover.containsMouse ? panel.tint(String(Theme.textMuted), Theme.opacityFaint) : "transparent"
                border.width: 1
                border.color: Theme.border

                Text {
                    anchors.centerIn: parent
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize12
                    color: Theme.textSecondary
                    text: "Cancelar"
                }

                MouseArea {
                    id: cancelHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: StreamStore.cancelConfirm()
                }
            }

            Rectangle {
                id: mainBtn
                width: StreamStore.confirming ? Math.round((parent.width - 8) * 0.58) : parent.width
                height: 40
                radius: Theme.radius8
                opacity: StreamStore.busy ? Theme.opacityDisabled : 1
                color: mainHover.containsMouse ? panel.tint(String(panel.mainColor), Theme.opacityFaint) : Theme.backgroundAlt
                border.width: 1
                border.color: (mainHover.containsMouse || StreamStore.confirming) ? panel.mainColor : Theme.border

                Text {
                    anchors.centerIn: parent
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize12
                    font.weight: Theme.fontWeightMedium
                    color: StreamStore.busy ? Theme.textMuted
                         : (mainHover.containsMouse ? panel.mainColor : Theme.textPrimary)
                    text: panel.mainLabel
                }

                MouseArea {
                    id: mainHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (!StreamStore.busy) StreamStore.toggle()
                }
            }
        }

        Text {
            width: parent.width
            wrapMode: Text.WordWrap
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSize9
            color: Theme.textDim
            text: StreamStore.on
                ? "Desactivar corta el acceso remoto: desde lejos no vas a poder volver a encenderlo."
                : "Encender tarda unos 10 s: Sunshine espera al compositor antes de abrir los puertos."
        }
    }
}
