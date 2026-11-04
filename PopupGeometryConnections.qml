import QtQuick

Item {
    id: root

    // PopupShell es un PanelWindow (QsWindow), NO un Item. Declararlo como
    // `property Item` hacia fallar la asignacion con
    // "Unable to assign PopupShell to QQuickItem" y popup quedaba en null,
    // lo que desconectaba ambos Connections de abajo. Se usa var para aceptar
    // cualquier ventana.
    property var popup: null
    property alias enabled: heightConn.enabled

    // No se llama heightChanged: ese nombre ya existe en Item (es la senal de
    // cambio de la propiedad height) y declararlo de nuevo rompia con
    // "Duplicate signal name: invalid override of property change signal".
    signal popupHeightChanged()

    Connections {
        id: heightConn
        target: popup ? popup.sheetItem : null
        function onHeightChanged() { root.popupHeightChanged() }
    }

    Connections {
        target: popup
        function onImplicitHeightChanged() { root.popupHeightChanged() }
    }
}
