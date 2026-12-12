import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray
import "."

// Iconos de aplicaciones en segundo plano (SNI), estilo bandeja de Windows.
// Se muestran arriba del reloj en la barra izquierda.
//
// La fuente es SystemTray.items: es la API nativa de Quickshell para
// StatusNotifierItem. No se escanea /proc para esto; tray-procs.py sigue
// existiendo como fallback para apps que no exponen ningun item SNI.
Item {
    id: root
    width: 30

    // La barra tiene poco sitio entre el grupo de herramientas y el reloj, y
    // ese grupo crece con las ventanas abiertas. LeftBar informa el espacio
    // libre; se muestran solo los iconos que caben. El resto sigue en TraySheet.
    property int availableHeight: 128
    readonly property int maxIcons: Math.min(4, Math.max(0, Math.floor(root.availableHeight / 32)))
    property var model: []
    readonly property int count: Math.min(root.model.length, root.maxIcons)

    // Altura determinista: Column.implicitHeight no siempre refleja a los
    // delegados de un Repeater (medido: childrenRect.h=32, implicitHeight=0),
    // lo que dejaba el Item de 0 px y los iconos invisibles.
    height: root.count * 32

    function iconSource(name) {
        if (!name) return ""
        if (name.indexOf("image://") === 0 || name.indexOf("/") === 0
            || name.indexOf("qrc:") === 0) return name
        return "image://icon/" + name
    }

    // Steam publica un item SNI que NO implementa Activate en DBus (solo
    // SecondaryActivate, que no levanta la ventana), asi que activate() no
    // hace nada. gtk-launch <id> ejecuta la entrada .desktop: si la app ya esta
    // abierta, el propio Steam reenfoca su ventana. DesktopEntries de
    // Quickshell no lista las apps en este entorno, por eso se usa gtk-launch.
    readonly property var desktopFallbacks: ({ steam: "steam" })

    Process {
        id: fallbackLauncher
        command: []
    }

    function activateItem(item) {
        if (!item) return
        const fb = root.desktopFallbacks[item.id]
        if (fb) {
            fallbackLauncher.command = ["gtk-launch", fb]
            fallbackLauncher.running = true
            return
        }
        item.activate()
    }

    function closeMenu() {
        trayMenu.closeNow()
    }

    function openMenu(item, cell) {
        if (!item || !item.hasMenu || !item.menu) return
        if (trayMenu.open && trayMenu.anchor.item === cell) {
            root.closeMenu()
            return
        }
        root.closeMenu()
        trayMenu.openAt(item.menu, cell)
    }

    // Los items de hardware/servicios del sistema ya tienen su widget en la
    // barra; aca solo queremos aplicaciones que quedaron corriendo.
    function isApp(item) {
        if (!item) return false
        if (item.category === Category.Hardware) return false
        if (item.category === Category.SystemServices) return false
        return (item.icon && item.icon !== "") || (item.title && item.title !== "")
    }

    function rebuild() {
        const src = (SystemTray.items && SystemTray.items.values) ? SystemTray.items.values : []
        const out = []
        for (let i = 0; i < src.length; i++) {
            if (isApp(src[i])) out.push(src[i])
        }
        root.model = out
    }

    Component.onCompleted: root.rebuild()

    onMaxIconsChanged: root.closeMenu()

    Connections {
        target: SystemTray.items
        function onValuesChanged() {
            root.closeMenu()
            root.rebuild()
        }
    }

    Repeater {
        id: trayRepeater
        model: root.model

        delegate: Item {
            required property var modelData
            required property int index

            readonly property bool shown: index < root.maxIcons
            width: 30
            height: 32
            y: index * 32
            visible: shown

            Item {
                id: cell
                anchors.top: parent.top
                width: 30
                height: 30

                Rectangle {
                    anchors.fill: parent
                    radius: Theme.radius6
                    color: area.containsMouse ? Theme.surfaceHover : "transparent"
                }

                Image {
                    id: ico
                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    source: root.iconSource(modelData.icon)
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    asynchronous: true
                    visible: modelData.icon && modelData.icon !== "" && status !== Image.Error
                }

                Text {
                    anchors.centerIn: parent
                    visible: !ico.visible
                    text: (modelData.title || modelData.id || "?").charAt(0).toUpperCase()
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSize12
                    color: area.containsMouse ? Theme.iconWidgetOpen : Theme.iconWidget
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.rightMargin: 3
                    anchors.top: parent.top
                    anchors.topMargin: 3
                    width: 6
                    height: 6
                    radius: 3
                    visible: modelData.status === Status.NeedsAttention
                    color: Theme.accentRedBright
                }

                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    onClicked: function(mouse) {
                        if (mouse.button === Qt.MiddleButton) {
                            modelData.secondaryActivate()
                        } else if (mouse.button === Qt.RightButton) {
                            if (modelData.hasMenu) root.openMenu(modelData, cell)
                            else root.activateItem(modelData)
                        } else if (modelData.onlyMenu && modelData.hasMenu) {
                            root.openMenu(modelData, cell)
                        } else {
                            root.activateItem(modelData)
                        }
                    }
                }
            }
        }
    }

    // Un solo popup para todos los iconos: se reancla al item clickeado. Asi
    // no puede quedar mas de un menu abierto y se cierra si el SNI desaparece.
    TrayMenu {
        id: trayMenu
        onCloseRequested: root.closeMenu()
    }
}
