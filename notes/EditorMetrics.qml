pragma Singleton
import QtQuick
import Quickshell
import quickshell 1.0
import "Inline.js" as Inline

Singleton {
    id: root

    property real zoom: 1.0
    readonly property real minZoom: 0.5
    readonly property real maxZoom: 3.0
    readonly property real zoomStep: 0.1

    readonly property real pageWidthBase: 794                       // A4 @96dpi (ver T3)
    readonly property real pageWidth: Math.round(pageWidthBase * zoom)

    // Resaltado (==texto==): Theme.color3 con transparencia para mantener legible el texto.
    readonly property string highlightBg: "rgba(" + Math.round(Theme.color3.r * 255) + ", "
        + Math.round(Theme.color3.g * 255) + ", " + Math.round(Theme.color3.b * 255) + ", 0.35)"
    onHighlightBgChanged: Inline.setHighlightBg(highlightBg)
    Component.onCompleted: Inline.setHighlightBg(highlightBg)

    function fs(px) { return Math.max(6, Math.round(px * root.zoom)); }

    readonly property int body:    fs(Theme.fontSizeBody)
    readonly property int caption: fs(Theme.fontSizeCaption)
    readonly property int title:   fs(Theme.fontSizeTitle)

    // F24: interlineado único. TextEdit no tiene lineHeight en Qt, así que
    // vista (Text) y edición (TextEdit) coinciden usando el natural 1.0 en Text.
    readonly property real lineHeight: 1.0

    // F25: tamaño de encabezado único (antes duplicado en BlockHeading y BlockList).
    // Los bloques nuevos (citas con ##) lo reutilizan en vez de copiar la tabla.
    function headingSize(level) {
        switch (level) {
            case 1: return fs(Theme.fontSizeTitle + 8);
            case 2: return fs(Theme.fontSizeTitle + 4);
            case 3: return title;
            case 4: return fs(Theme.fontSizeBody + 2);
            case 5: return body;
            case 6: return fs(Theme.fontSizeCaption + 1);
            default: return title;
        }
    }

    function setZoom(z)  { root.zoom = Math.max(minZoom, Math.min(maxZoom, Math.round(z * 100) / 100)); }
    function zoomIn()    { setZoom(root.zoom + zoomStep); }
    function zoomOut()   { setZoom(root.zoom - zoomStep); }
    function zoomReset() { setZoom(1.0); }
}
