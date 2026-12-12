import QtQuick
import Quickshell
import Quickshell.Hyprland
import "."

// Menu contextual de bandeja dibujado en QML, en vez del QMenu nativo de Qt
// Widgets que usa QsMenuAnchor. El native no expone palette ni fuente, por lo
// que siempre salia blanco con letra simple. Aca cada color es un binding a
// Theme.* y por eso sigue el switch dark/light en vivo.
//
// El handle puede ser un menu de SystemTrayItem o una entrada con submenu
// (QsMenuEntry). QsMenuOpener entiende ambos porque QsMenuEntry hereda de
// QsMenuHandle.
PopupWindow {
    id: menu

    property var handle: null
    property bool open: false
    property bool isSubmenu: false
    property int depth: 0
    property var parentMenu: null
    property var entries: []
    property int selectedIndex: -1
    property var submenu: null
    property var openSubmenuEntry: null
    property bool _closing: false
    property bool noAnim: false
    // La ventana sigue viva mientras se reproduce la animacion de salida.
    property bool _windowVisible: false
    property var focusWindows: {
        let list = [menu]
        let sub = menu.submenu
        while (sub) {
            list.push(sub)
            sub = sub.submenu
        }
        return list
    }

    signal closeRequested()

    readonly property int rowHeight: 28
    readonly property int separatorHeight: 9
    readonly property int verticalPadding: 6
    readonly property int flare: 15

    readonly property int menuWidth: {
        let w = 0
        for (const e of menu.entries) {
            if (!e || e.isSeparator) continue
            let extra = 0
            if (e.hasChildren) extra += 18
            if (e.checkState !== Qt.Unchecked) extra += 18
            w = Math.max(w, metrics.advanceWidth(e.text || "") + extra)
        }
        return Math.min(360, Math.max(190, w + 52))
    }

    readonly property int menuHeight: {
        let h = menu.verticalPadding * 2
        for (const e of menu.entries)
            h += (e && e.isSeparator) ? menu.separatorHeight : menu.rowHeight
        return Math.max(menu.verticalPadding * 2, h)
    }

    readonly property int sheetHeight: menu.menuHeight + menu.flare * 2

    readonly property color backgroundColor: Theme.background

    implicitWidth: menu.menuWidth
    implicitHeight: menu.sheetHeight
    color: "transparent"
    grabFocus: false
    visible: menu._windowVisible

    // La ventana se ancla al icono SNI (o a la fila padre, en submenus). La
    // posicion se calcula al mostrar; adjustment evita que se salga de pantalla.
    // El cell del icono tiene 30 px y arranca en x=3 dentro de la barra de
    // 36. Anclar a su borde derecho con 3 px de margen deja el popup en x=36,
    // igual que PopupShell.margins.left, sin tapar el icono.
    anchor.edges: Edges.Right
    anchor.gravity: Edges.Right
    anchor.margins.left: menu.isSubmenu ? 2 : 30
    anchor.margins.right: menu.isSubmenu ? 2 : 6
    anchor.margins.top: 2
    anchor.margins.bottom: 2
    anchor.adjustment: PopupAdjustment.Flip | PopupAdjustment.Slide

    FontMetrics {
        id: metrics
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSize12
    }

    QsMenuOpener {
        id: opener
        menu: menu.handle
    }

    Connections {
        target: opener
        function onChildrenChanged() { menu.refreshEntries() }
        function onMenuChanged() { menu.refreshEntries() }
    }

    Connections {
        target: opener.children
        enabled: opener.children !== null
        function onValuesChanged() { menu.refreshEntries() }
    }

    onOpenChanged: {
        if (menu.open) {
            exitTimer.stop()
        } else if (menu._windowVisible) {
            host.x = -menu.menuWidth
            exitTimer.start()
        }
    }

    function iconSource(name) {
        if (!name) return ""
        if (name.indexOf("image://") === 0 || name.indexOf("/") === 0
            || name.indexOf("qrc:") === 0) return name
        return "image://icon/" + name
    }

    function refreshEntries() {
        const vals = (opener.children && opener.children.values)
            ? opener.children.values
            : []
        menu.entries = Array.prototype.slice.call(vals)
        if (menu.selectedIndex < 0 || menu.selectedIndex >= menu.entries.length)
            menu.selectedIndex = menu.firstEnabled()
    }

    function firstEnabled() {
        for (let i = 0; i < menu.entries.length; i++) {
            const e = menu.entries[i]
            if (e && !e.isSeparator && e.enabled) return i
        }
        return -1
    }

    function setSelected(i) {
        if (i === menu.selectedIndex) return
        menu.selectedIndex = i
        const e = menu.entries[i]
        if (e && e.hasChildren && e.enabled) submenuTimer.restart()
        else submenuTimer.stop()
    }

    function moveSelection(delta) {
        if (menu.entries.length === 0) return
        let i = menu.selectedIndex
        for (let n = 0; n < menu.entries.length; n++) {
            i = (i + delta + menu.entries.length) % menu.entries.length
            const e = menu.entries[i]
            if (e && !e.isSeparator && e.enabled) {
                menu.setSelected(i)
                return
            }
        }
    }

    function focusContent() {
        content.forceActiveFocus()
    }

    function openAt(handleValue, anchorItem) {
        if (menu.open || menu._windowVisible) menu.closeNow()
        menu.handle = handleValue
        if (anchorItem) {
            menu.anchor.item = anchorItem
            menu.anchor.updateAnchor()
        }
        menu.refreshEntries()
        menu.selectedIndex = menu.firstEnabled()
        menu._closing = false
        exitTimer.stop()
        menu._windowVisible = true
        menu.visible = true
        menu.noAnim = true
        host.x = -menu.menuWidth
        menu.noAnim = false
        menu.open = true
        Qt.callLater(function() {
            host.x = 0
            menu.focusContent()
        })
    }

    function closeSubmenu() {
        submenuTimer.stop()
        menu.openSubmenuEntry = null
        if (menu.submenu) {
            const old = menu.submenu
            menu.submenu = null
            old.closeNow()
            old.destroy()
        }
    }

    function sendClosedToEntries() {
        for (const e of menu.entries) {
            if (e && e.sendClosed) e.sendClosed()
        }
    }

    function closeNow() {
        if (menu._closing) return
        menu._closing = true
        const wasOpen = menu.open || menu.visible
        menu.open = false
        menu.closeSubmenu()
        if (wasOpen) menu.sendClosedToEntries()
        menu.selectedIndex = -1
        menu._closing = false
    }

    function openSubmenu(entry, rowItem) {
        if (!entry || !entry.hasChildren || !entry.enabled) return
        if (menu.openSubmenuEntry === entry && menu.submenu) return

        menu.closeSubmenu()
        const component = Qt.createComponent("TrayMenu.qml")
        if (component.status !== Component.Ready) {
            console.warn("TrayMenu: no pude crear submenu:", component.errorString())
            return
        }

        const sub = component.createObject(menu)
        if (!sub) return
        sub.isSubmenu = true
        sub.depth = menu.depth + 1
        sub.parentMenu = menu
        sub.closeRequested.connect(function() { menu.closeRequested() })
        menu.submenu = sub
        menu.openSubmenuEntry = entry
        sub.openAt(entry, rowItem)
    }

    function activateIndex(i) {
        const e = menu.entries[i]
        if (!e || e.isSeparator || !e.enabled) return
        if (e.hasChildren) {
            menu.openSubmenu(e, rows.itemAt(i))
            return
        }
        if (e.sendTriggered) e.sendTriggered()
        else e.triggered()
        menu.closeRequested()
    }

    Item {
        id: host
        x: 0
        width: menu.menuWidth
        height: menu.sheetHeight
        clip: true

        Behavior on x {
            enabled: !menu.noAnim
            NumberAnimation {
                duration: 380
                easing.type: Easing.OutCubic
            }
        }

        Item {
            id: content
            width: menu.menuWidth
            height: menu.menuHeight
            y: menu.flare
            focus: true

        Keys.onPressed: function(event) {
                let handled = true
            switch (event.key) {
            case Qt.Key_Up:
                menu.moveSelection(-1)
                break
            case Qt.Key_Down:
                menu.moveSelection(1)
                break
            case Qt.Key_Home:
                menu.setSelected(menu.firstEnabled())
                break
            case Qt.Key_End:
                for (let i = menu.entries.length - 1; i >= 0; i--) {
                    const e = menu.entries[i]
                    if (e && !e.isSeparator && e.enabled) {
                        menu.setSelected(i)
                        break
                    }
                }
                break
            case Qt.Key_Return:
            case Qt.Key_Enter:
            case Qt.Key_Space:
                if (menu.selectedIndex >= 0) menu.activateIndex(menu.selectedIndex)
                break
            case Qt.Key_Right:
                if (menu.selectedIndex >= 0) {
                    const e = menu.entries[menu.selectedIndex]
                    if (e && e.hasChildren && e.enabled)
                        menu.openSubmenu(e, rows.itemAt(menu.selectedIndex))
                }
                break
            case Qt.Key_Left:
            case Qt.Key_Escape:
                if (menu.isSubmenu) {
                    const parent = menu.parentMenu
                    menu.closeNow()
                    if (parent) {
                        parent.closeSubmenu()
                        parent.focusContent()
                    }
                } else {
                    menu.closeRequested()
                }
                break
            default:
                handled = false
            }
            if (handled) event.accepted = true
        }

        SheetCanvas {
            id: menuBackground
            sheetWidth: menu.menuWidth
            bodyHeight: menu.sheetHeight - menu.flare * 2
            bottomRadius: Theme.radius16
            flare: menu.flare
        }

        Item {
            anchors.fill: parent

            Column {
                anchors.fill: parent
                anchors.margins: menu.verticalPadding

                Repeater {
                    id: rows
                    model: menu.entries

                    delegate: Item {
                        required property var modelData
                        required property int index

                        property var entry: modelData
                        readonly property bool selected: menu.selectedIndex === index
                            && !entry.isSeparator && entry.enabled

                        width: parent.width
                        height: entry.isSeparator ? menu.separatorHeight : menu.rowHeight

                        Rectangle {
                            anchors.fill: parent
                            radius: entry.isSeparator ? 0 : Theme.radius4
                            color: selected ? Theme.surfaceHover : "transparent"
                            visible: !entry.isSeparator
                        }

                        Rectangle {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            height: 1
                            color: Theme.border
                            opacity: 0.55
                            visible: entry.isSeparator
                        }

                        Image {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: 14
                            height: 14
                            source: menu.iconSource(entry.icon || "")
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            asynchronous: true
                            visible: !entry.isSeparator && source !== ""
                                && status !== Image.Error
                        }

                        Text {
                            id: label
                            anchors.left: parent.left
                            anchors.leftMargin: (entry.icon && entry.icon !== "") ? 30 : 10
                            anchors.right: indicator.left
                            anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            text: entry.text || ""
                            elide: Text.ElideRight
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize12
                            font.weight: selected ? Theme.fontWeightMedium : Theme.fontWeightNormal
                            color: !entry.enabled ? Theme.textDisabled
                                : selected ? Theme.textPrimary : Theme.textSecondary
                            visible: !entry.isSeparator
                        }

                        Text {
                            id: indicator
                            anchors.right: parent.right
                            anchors.rightMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            text: entry.hasChildren ? "›"
                                : entry.checkState === Qt.Checked ? "✓"
                                : entry.checkState === Qt.PartiallyChecked ? "–" : ""
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSize12
                            color: entry.enabled ? Theme.textMuted : Theme.textDisabled
                            visible: !entry.isSeparator && text !== ""
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: !entry.isSeparator
                            cursorShape: entry.enabled ? Qt.PointingHandCursor
                                : Qt.ArrowCursor
                            onEntered: {
                                menu.setSelected(index)
                                if (menu.submenu && menu.openSubmenuEntry !== entry)
                                    menu.closeSubmenu()
                            }
                            onClicked: menu.activateIndex(index)
                        }
                    }
                }
            }
        }

        Timer {
            id: submenuTimer
            interval: 180
            running: false
            onTriggered: {
                const e = menu.entries[menu.selectedIndex]
                if (e && e.hasChildren && e.enabled)
                    menu.openSubmenu(e, rows.itemAt(menu.selectedIndex))
            }
        }
    }
    }

    HyprlandFocusGrab {
        windows: menu.focusWindows
        active: !menu.isSubmenu && menu._windowVisible
        onCleared: {
                if (menu.open) menu.closeRequested()
        }
    }

    Timer {
        id: exitTimer
        interval: 400
        running: false
        onTriggered: {
            menu._windowVisible = false
            menu.visible = false
        }
    }
}
