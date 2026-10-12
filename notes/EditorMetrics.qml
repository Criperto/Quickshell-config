pragma Singleton
import QtQuick
import Quickshell
import quickshell 1.0

Singleton {
    id: root

    property real zoom: 1.0
    readonly property real minZoom: 0.5
    readonly property real maxZoom: 3.0
    readonly property real zoomStep: 0.1

    readonly property real pageWidthBase: 794                       // A4 @96dpi (ver T3)
    readonly property real pageWidth: Math.round(pageWidthBase * zoom)

    function fs(px) { return Math.max(6, Math.round(px * root.zoom)); }

    readonly property int body:    fs(Theme.fontSizeBody)
    readonly property int caption: fs(Theme.fontSizeCaption)
    readonly property int title:   fs(Theme.fontSizeTitle)

    // F24: interlineado único vista/edición (valor de reposo 1.25).
    // Todos los Text y TextEdit de párrafo, cita, lista y encabezado lo usan.
    readonly property real lineHeight: 1.25

    function setZoom(z)  { root.zoom = Math.max(minZoom, Math.min(maxZoom, Math.round(z * 100) / 100)); }
    function zoomIn()    { setZoom(root.zoom + zoomStep); }
    function zoomOut()   { setZoom(root.zoom - zoomStep); }
    function zoomReset() { setZoom(1.0); }
}
