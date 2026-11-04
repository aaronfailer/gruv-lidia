import QtQuick
import "."

  Item {
      id: sheet
      readonly property int sheetWidth: 460
      readonly property int lipHeight: 0
      // Mas alta que antes: entran la fila de chips de recurso y el pie con los
      // procesos que no son servicios.
      readonly property int bodyHeight: 680
      readonly property int bottomRadius: 16
      readonly property int flare: 15
      // PopupShell lee esto para no cerrar la hoja a los 300ms mientras se
      // escribe en el buscador: con la busqueda activa espera 800ms.
      property alias searchActive: panel.searchActive
      signal requestClose()
      function forceSearchFocus() { panel.forceSearchFocus() }
      width: sheetWidth
      height: bodyHeight
  
      SheetCanvas {
          sheetWidth: sheet.sheetWidth
          bodyHeight: sheet.bodyHeight
          bottomRadius: sheet.bottomRadius
          flare: sheet.flare
      }
  
      ServicePanel {
          id: panel
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          height: sheet.bodyHeight
          onRequestClose: sheet.requestClose()
      }
  }
