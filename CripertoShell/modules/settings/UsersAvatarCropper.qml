// UsersAvatarCropper.qml — modal overlay para recortar el avatar elegido.
// El círculo es FIJO en el centro; la imagen se mueve/zoomea debajo.
// Al confirmar genera un PNG 256×256 en /tmp vía ImageMagick `convert`.

import "."
import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

Item {
    id: root

    property bool open: false
    property string outputPath: ""
    property string errorText: ""
    signal cropped(string path)

    // Estado de zoom/pan
    property real imgScale: 1.0
    property real panX: 0
    property real panY: 0
    property real baseWidth: 0
    property real baseHeight: 0
    readonly property real cropSize: 260

    // Helpers

    function cancel() {
        root.errorText = ""
        root.open = false
        UsersState.pickedAvatarPath = ""
    }

    // Asegura que la imagen nunca abandone el área del círculo de recorte.
    function clampPan() {
        var pw = previewRect.width  > 0 ? previewRect.width  : 448
        var ph = previewRect.height > 0 ? previewRect.height : 400
        var w  = baseWidth  * imgScale
        var h  = baseHeight * imgScale
        var cropLeft   = (pw - cropSize) / 2
        var cropRight  = cropLeft  + cropSize
        var cropTop    = (ph - cropSize) / 2
        var cropBottom = cropTop   + cropSize

        // panX: imagen debe cubrir el borde izq (panX <= cropLeft)
        //       y el borde der (panX + w >= cropRight → panX >= cropRight - w)
        if (w >= cropSize) {
            panX = Math.max(cropRight - w, Math.min(cropLeft, panX))
        } else {
            panX = (pw - w) / 2
        }

        if (h >= cropSize) {
            panY = Math.max(cropBottom - h, Math.min(cropTop, panY))
        } else {
            panY = (ph - h) / 2
        }
    }

    // Inicializa zoom/pan cuando carga la imagen.
    // Se llama via Qt.callLater para garantizar que el layout de previewRect
    // ya esté calculado (width/height válidos).
    function initFromImage() {
        if (srcImage.status !== Image.Ready) return
        var sw = srcImage.sourceSize.width
        var sh = srcImage.sourceSize.height
        if (sw <= 0 || sh <= 0) return

        var pw = previewRect.width  > 0 ? previewRect.width  : 448
        var ph = previewRect.height > 0 ? previewRect.height : 400

        // Escala inicial: la imagen llena exactamente el círculo de recorte
        var fitScale = Math.max(cropSize / sw, cropSize / sh)
        root.imgScale   = fitScale
        root.baseWidth  = sw
        root.baseHeight = sh

        // Centrar la imagen en el área de preview
        root.panX = (pw - sw * fitScale) / 2
        root.panY = (ph - sh * fitScale) / 2
        root.clampPan()
    }

    function applyCrop() {
        if (srcImage.status !== Image.Ready) return
        if (srcImage.width <= 0 || srcImage.height <= 0) return

        var pw = previewRect.width  > 0 ? previewRect.width  : 448
        var ph = previewRect.height > 0 ? previewRect.height : 400

        // Posición del borde superior-izquierdo del círculo en render-space
        var cropLeft = (pw - cropSize) / 2
        var cropTop  = (ph - cropSize) / 2

        // Relación píxeles fuente / píxeles render
        // srcImage.width = sourceSize.width * imgScale → scaleX = 1/imgScale
        var scaleX = srcImage.sourceSize.width  / srcImage.width
        var scaleY = srcImage.sourceSize.height / srcImage.height

        // Posición del círculo relativa al origen de la imagen (render-space)
        var circleXInImg = cropLeft - root.panX
        var circleYInImg = cropTop  - root.panY

        // Convertir a píxeles de la imagen fuente
        var cx = Math.max(0, Math.round(circleXInImg * scaleX))
        var cy = Math.max(0, Math.round(circleYInImg * scaleY))
        var cw = Math.min(srcImage.sourceSize.width  - cx, Math.round(cropSize * scaleX))
        var ch = Math.min(srcImage.sourceSize.height - cy, Math.round(cropSize * scaleY))

        root.errorText = ""
        if (typeof DependencyService !== "undefined"
                && !DependencyService.has("magick")
                && !DependencyService.has("convert")) {
            DependencyService.require("magick", I18n.t("config.users.crop_title", "Recortar imagen"))
            root.errorText = I18n.t("config.users.crop_missing_magick", "Falta ImageMagick (magick / convert) para recortar la imagen.")
            return
        }

        var src = String(UsersState.pickedAvatarPath).replace(/^file:\/\//, "")
        var ts  = Date.now()
        var dst = "/tmp/qs-avatar-" + ts + ".png"

        cropProc.command = ["sh", "-c",
            "bin=''; " +
            "if command -v magick >/dev/null 2>&1; then bin=magick; " +
            "elif command -v convert >/dev/null 2>&1; then bin=convert; " +
            "else exit 127; fi; " +
            "\"$bin\" \"$1\" -crop \"$2\" +repage -resize 256x256 \"$3\" && printf '%s\\n' \"$3\"",
            "_", src, cw + "x" + ch + "+" + cx + "+" + cy, dst
        ]
        cropProc.running = false
        cropProc.running = true
    }

    // Conexiones

    Connections {
        target: UsersState
        function onPickedAvatarPathChanged() {
            if (UsersState.pickedAvatarPath !== "") {
                // Resetear estado antes de abrir
                root.errorText  = ""
                root.imgScale   = 1.0
                root.panX       = 0
                root.panY       = 0
                root.baseWidth  = 0
                root.baseHeight = 0
                root.open = true
            }
        }
    }

    Process {
        id: cropProc
        stdout: StdioCollector {
            onStreamFinished: {
                var out = text.replace(/\s+$/, "")
                if (out !== "") {
                    root.outputPath = out
                    UsersState.pendingAvatarTempPath = out
                    root.cropped(out)
                    root.open = false
                    UsersState.pickedAvatarPath = ""
                }
            }
        }
        onExited: (code, status) => {
            if (code === 127 || code === 126) {
                console.warn("[UsersAvatarCropper] ImageMagick (magick/convert) no encontrado, code:", code)
                if (typeof DependencyService !== "undefined")
                    DependencyService.require("magick", I18n.t("config.users.crop_title", "Recortar imagen"))
                root.errorText = I18n.t("config.users.crop_missing_magick", "Falta ImageMagick (magick / convert) para recortar la imagen.")
                return
            }
            if (code !== 0) {
                console.warn("[UsersAvatarCropper] magick/convert falló código", code)
                root.errorText = I18n.t("config.users.crop_error", "No se pudo recortar la imagen.")
            }
        }
    }

    // Dimmer + bloqueo de clicks
    Rectangle {
        anchors.fill: parent
        visible: root.open
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, 0.0, 0.55)
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onWheel: (wheel) => wheel.accepted = true
        }
    }

    // Modal
    Rectangle {
        id: modal
        visible: root.open
        anchors.centerIn: parent
        width: 480
        height: 560
        radius: 14
        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation,
                       Math.min(1, Theme.surface.hsvValue + 0.06), 1)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                              Theme.text.hsvValue, 0.10)
        border.width: 1

        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 16
            spacing: 12

            Text {
                Layout.fillWidth: true
                text: I18n.t("config.users.crop_title", "Recortar imagen")
                color: Theme.text
                font.pixelSize: 18
                font.bold: true
                font.family: Theme.fontFamilyDisplay
            }

            // Área de preview
            // Círculo FIJO en el centro. La imagen se mueve/zoomea debajo.
            Rectangle {
                id: previewRect
                Layout.fillWidth: true
                Layout.preferredHeight: 400
                radius: 8
                color: "#1a1a1a"
                clip: true

                // Coordenadas del borde sup-izq del círculo dentro del preview
                readonly property real cx: (width  - root.cropSize) / 2
                readonly property real cy: (height - root.cropSize) / 2

                // Imagen movible/zoomeable
                // fillMode: Image.Stretch → la imagen llena el item (width/height)
                Image {
                    id: srcImage
                    fillMode: Image.Stretch
                    smooth: true
                    asynchronous: true
                    source: {
                        var p = UsersState.pickedAvatarPath
                        if (!p || p === "") return ""
                        return p.startsWith("file://") ? p : ("file://" + p)
                    }

                    // Posición y tamaño controlados manualmente
                    x: root.panX
                    y: root.panY
                    width:  sourceSize.width  > 0 ? sourceSize.width  * root.imgScale : 0
                    height: sourceSize.height > 0 ? sourceSize.height * root.imgScale : 0

                    onStatusChanged: {
                        if (status === Image.Ready)
                            Qt.callLater(root.initFromImage)
                    }
                }

                // Sombras alrededor del círculo
                // (declaradas antes del panArea para que queden DEBAJO en z-order)
                Rectangle {  // top
                    x: 0; y: 0
                    width: parent.width
                    height: Math.max(0, previewRect.cy)
                    color: "#90000000"
                }
                Rectangle {  // bottom
                    x: 0; y: previewRect.cy + root.cropSize
                    width: parent.width
                    height: Math.max(0, parent.height - y)
                    color: "#90000000"
                }
                Rectangle {  // left
                    x: 0; y: previewRect.cy
                    width: Math.max(0, previewRect.cx)
                    height: root.cropSize
                    color: "#90000000"
                }
                Rectangle {  // right
                    x: previewRect.cx + root.cropSize; y: previewRect.cy
                    width: Math.max(0, parent.width - x)
                    height: root.cropSize
                    color: "#90000000"
                }

                // Círculo de recorte (doble anillo: siempre visible)
                // Anillo exterior oscuro → contrasta con fondos claros
                Rectangle {
                    x: previewRect.cx - 2
                    y: previewRect.cy - 2
                    width:  root.cropSize + 4
                    height: root.cropSize + 4
                    radius: width / 2
                    color: "transparent"
                    border.color: "#b0000000"
                    border.width: 3
                    visible: srcImage.status === Image.Ready
                }
                // Anillo interior blanco → contrasta con fondos oscuros
                Rectangle {
                    id: cropCircle
                    x: previewRect.cx
                    y: previewRect.cy
                    width:  root.cropSize
                    height: root.cropSize
                    radius: width / 2
                    color: "transparent"
                    border.color: "white"
                    border.width: 2
                    visible: srcImage.status === Image.Ready
                }

                // MouseArea de pan + zoom
                // Declarado AL FINAL para estar encima de todo en z-order
                // y recibir los eventos de mouse correctamente.
                MouseArea {
                    id: panArea
                    anchors.fill: parent
                    cursorShape: Qt.OpenHandCursor

                    property real startPanX: 0
                    property real startPanY: 0
                    property real startMouseX: 0
                    property real startMouseY: 0

                    onPressed: (mouse) => {
                        startPanX   = root.panX
                        startPanY   = root.panY
                        startMouseX = mouse.x
                        startMouseY = mouse.y
                        cursorShape = Qt.ClosedHandCursor
                    }
                    onReleased: { cursorShape = Qt.OpenHandCursor }
                    onPositionChanged: (mouse) => {
                        if (pressed) {
                            root.panX = startPanX + (mouse.x - startMouseX)
                            root.panY = startPanY + (mouse.y - startMouseY)
                            root.clampPan()
                        }
                    }
                    onWheel: (wheel) => {
                        var minScale = Math.max(
                            root.cropSize / Math.max(1, root.baseWidth),
                            root.cropSize / Math.max(1, root.baseHeight)
                        )
                        var oldScale = root.imgScale
                        var factor   = wheel.angleDelta.y > 0 ? 1.1 : (1 / 1.1)
                        var newScale = Math.max(minScale, Math.min(8.0, oldScale * factor))

                        // Zoom centrado en la posición del cursor
                        var ratio  = newScale / oldScale
                        root.panX  = wheel.x + (root.panX - wheel.x) * ratio
                        root.panY  = wheel.y + (root.panY - wheel.y) * ratio
                        root.imgScale = newScale
                        root.clampPan()
                        wheel.accepted = true
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: I18n.t("config.users.crop_hint",
                             "Arrastrá para mover · rueda del mouse para hacer zoom")
                color: Theme.muted
                font.pixelSize: 11
                font.family: Theme.fontFamily
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }

            Text {
                visible: root.errorText !== ""
                Layout.fillWidth: true
                text: root.errorText
                color: Theme.danger
                font.pixelSize: 12
                font.family: Theme.fontFamily
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }

            Item { Layout.fillHeight: true }

            // Footer
            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 8
                spacing: 8

                Item { Layout.fillWidth: true }

                // Cancelar (outline)
                Rectangle {
                    id: cancelBtn
                    implicitWidth: cancelTxt.implicitWidth + 28
                    implicitHeight: 36
                    radius: 8
                    color: cancelMA.pressed
                        ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                                  Theme.text.hsvValue, 0.16)
                        : cancelHov.containsMouse
                            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                                      Theme.text.hsvValue, 0.10)
                            : "transparent"
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                                          Theme.text.hsvValue, 0.25)
                    border.width: 1
                    Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 100 } }

                    HoverHandler { id: cancelHov }

                    Text {
                        id: cancelTxt
                        anchors.centerIn: parent
                        text: I18n.t("config.users.cancel", "Cancelar")
                        color: Theme.text
                        font.pixelSize: 12
                        font.family: Theme.fontFamily
                    }

                    MouseArea {
                        id: cancelMA
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.cancel()
                    }
                }

                // Aplicar (filled accent)
                Rectangle {
                    id: applyBtn
                    readonly property bool _enabled: srcImage.status === Image.Ready
                    implicitWidth: applyTxt.implicitWidth + 32
                    implicitHeight: 36
                    radius: 8
                    opacity: _enabled ? 1.0 : 0.45
                    color: applyMA.pressed
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation,
                                  Theme.accent.hsvValue, 0.55)
                        : applyHov.containsMouse
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation,
                                      Theme.accent.hsvValue, 0.42)
                            : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation,
                                      Theme.accent.hsvValue, 0.28)
                    Behavior on color { enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive; ColorAnimation { duration: 100 } }

                    HoverHandler { id: applyHov }

                    Text {
                        id: applyTxt
                        anchors.centerIn: parent
                        text: I18n.t("config.users.crop_confirm", "Aplicar recorte")
                        color: Theme.text
                        font.pixelSize: 12
                        font.family: Theme.fontFamily
                        font.bold: true
                    }

                    MouseArea {
                        id: applyMA
                        anchors.fill: parent
                        enabled: applyBtn._enabled
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                        onClicked: root.applyCrop()
                    }
                }
            }
        }
    }

    Component.onDestruction: {
        if (cropProc.running) cropProc.running = false
    }
}
