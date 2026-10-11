// NotesScrollBar.qml — ScrollBar vertical con el estilo de la configapp (F3)
//
// Réplica del patrón inline usado en el resto del shell (ej.
// modules/sidepanel/components/NotificationSection.qml): mismo ancho (4px),
// radio, color de Theme y gating con la opción global "Desactivar scrollbars".
// No existe un componente compartido en el qmldir raíz, por eso vive acá.
// Uso:  ScrollBar.vertical: NotesScrollBar {}
import QtQuick
import QtQuick.Controls
import quickshell 1.0

ScrollBar {
    id: root

    policy: Theme.hideScrollbars ? ScrollBar.AlwaysOff : ScrollBar.AsNeeded
    visible: !Theme.hideScrollbars && (size < 1.0)

    // Sin width/height fijos: el grosor (4px) sale del contentItem y vale para
    // uso vertical (ScrollBar.vertical) y horizontal (ScrollBar.horizontal).
    contentItem: Rectangle {
        implicitWidth: 4
        implicitHeight: 4
        radius: 2
        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.4)
    }
}
