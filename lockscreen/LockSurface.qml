import "."
import quickshell 1.0
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Services.Mpris
import Quickshell.Hyprland

Rectangle {
    id: root

    required property LockContext context
    property var screen: null

    readonly property var _monitor: {
        if (!screen) return null
        var mons = Hyprland.monitors?.values ?? []
        for (var i = 0; i < mons.length; i++)
            if (mons[i].name === screen.name) return mons[i]
        return null
    }
    readonly property int _currentWs: _monitor?.activeWorkspace?.id ?? 1

    readonly property int _totalWs: {
        var ws = Hyprland.workspaces?.values ?? []
        var m = 0
        for (var i = 0; i < ws.length; i++)
            if ((ws[i].id ?? 0) > m) m = ws[i].id
        return Math.max(m, 10)
    }

    readonly property bool isParallaxEnabled: !GamemodeService.gamemodeActive && WallpaperConfig.enableParallax

    readonly property real workspaceFrac: {
        if (!isParallaxEnabled) return 0
        var f = (_currentWs - 1) / Math.max(1, _totalWs - 1)
        return f - 0.5
    }

    color:   "transparent"
    opacity: 1

    // Cuando está en true, el cuadrado principal (reloj+contraseña) desaparece
    // y se muestra el reproductor expandido. Cambiarlo dispara todas las animaciones.
    property bool mediaExpanded: false

    // ─────────────────────────────────────────────────────────────────────────
    // COLOR DE PORTADA
    // Extractor propio del lockscreen (proceso aislado, no comparte el del bar).
    // Calcula color promedio dominante de la portada y lo escribe en MediaColors.
    // ─────────────────────────────────────────────────────────────────────────
    readonly property bool hasCover: mediaBox.player !== null
        && (mediaBox.player.trackArtUrl || "") !== ""
    readonly property color mediaAccent: hasCover ? MediaColors.accentColor : Theme.accent
    // WCAG luminance + umbral 0.179 (ver MediaColors.qml)
    readonly property color mediaIconText: MediaColors.textOn(mediaAccent)
    // Icono adaptativo sobre Theme.color2 (compact player) — reactivo a pywal
    readonly property color compactIconText: MediaColors.textOn(Theme.color2)

    // Offscreen + opacity 0 + visible default true: Canvas necesita scene graph
    // pa pintar. visible:false lo cullearía y nunca correría onPaint.
    Canvas {
        id: colorExtractor
        x: -1000
        y: -1000
        opacity: 0
        width: 50; height: 50
        renderTarget: Canvas.Image

        function refresh() {
            Qt.callLater(function() {
                if (!root.hasCover) return
                var url = mediaBox.player ? (mediaBox.player.trackArtUrl || "") : ""
                if (!url) return
                if (isImageLoaded(url)) requestPaint()
                else loadImage(url)
            })
        }
        // Initial paint — onPlayerChanged no dispara con valor inicial,
        // así que sin estos hooks nunca se renderea cuando lockscreen abre
        // con player ya activo.
        onAvailableChanged: if (available) refresh()
        Component.onCompleted: Qt.callLater(refresh)
        onImageLoaded: requestPaint()
        onPaint: {
            if (!root.hasCover) return
            var url = mediaBox.player ? (mediaBox.player.trackArtUrl || "") : ""
            if (!url || !isImageLoaded(url)) return

            var ctx = getContext("2d")
            ctx.clearRect(0, 0, width, height)
            ctx.drawImage(url, 0, 0, width, height)
            var data = ctx.getImageData(0, 0, width, height)
            if (!data || !data.data || data.data.length === 0) return

            var px = data.data, count = px.length / 4

            // 18 hue buckets (20 degrees each)
            var buckets = [];
            for (var k = 0; k < 18; k++) {
                buckets.push({ count: 0, r: 0, g: 0, b: 0, s: 0, v: 0 });
            }

            var totalR = 0, totalG = 0, totalB = 0;
            var vibrantCount = 0;

            for (var i = 0; i < px.length; i += 4) {
                var pr = px[i] / 255;
                var pg = px[i + 1] / 255;
                var pb = px[i + 2] / 255;

                totalR += pr;
                totalG += pg;
                totalB += pb;

                // RGB to HSV
                var max = Math.max(pr, pg, pb), min = Math.min(pr, pg, pb);
                var h = 0, s = 0, v = max, d = max - min;
                s = (max === 0) ? 0 : d / max;
                if (max !== min) {
                    if      (max === pr) h = (pg - pb) / d + (pg < pb ? 6 : 0);
                    else if (max === pg) h = (pb - pr) / d + 2;
                    else                 h = (pr - pg) / d + 4;
                    h /= 6;
                }

                // Filter out neutral pixels (too dark, too light, or desaturated)
                if (s > 0.15 && v > 0.15 && v < 0.95) {
                    var idx = Math.floor(h * 18) % 18;
                    var bkt = buckets[idx];
                    bkt.count++;
                    bkt.r += pr;
                    bkt.g += pg;
                    bkt.b += pb;
                    bkt.s += s;
                    bkt.v += v;
                    vibrantCount++;
                }
            }

            var finalH = 0, finalS = 0, finalV = 0.8;
            var hasColor = false;

            // Require at least 5% of pixels to be vibrant to avoid color hijacking on mostly monochrome covers
            var vibrantRatio = vibrantCount / count;

            if (vibrantCount > 0 && vibrantRatio >= 0.05) {
                var bestBkt = null;
                var maxScore = -1;
                for (var j = 0; j < 18; j++) {
                    var b = buckets[j];
                    if (b.count > 0) {
                        var avgS = b.s / b.count;
                        var avgV = b.v / b.count;
                        // Score formula: population * saturation^2 * value
                        var score = b.count * avgS * avgS * avgV;
                        if (score > maxScore) {
                            maxScore = score;
                            bestBkt = b;
                        }
                    }
                }

                if (bestBkt) {
                    var br = bestBkt.r / bestBkt.count;
                    var bg = bestBkt.g / bestBkt.count;
                    var bb = bestBkt.b / bestBkt.count;

                    // Convert best bucket average RGB to HSV
                    var bMax = Math.max(br, bg, bb), bMin = Math.min(br, bg, bb);
                    var bh = 0, bs = 0, bv = bMax, bd = bMax - bMin;
                    bs = (bMax === 0) ? 0 : bd / bMax;
                    if (bMax !== bMin) {
                        if      (bMax === br) bh = (bg - bb) / bd + (bg < bb ? 6 : 0);
                        else if (bMax === bg) bh = (bb - br) / bd + 2;
                        else                  bh = (br - bg) / bd + 4;
                        bh /= 6;
                    }

                    finalH = bh;
                    // Proportional saturation scaling to preserve monochrome/pastel look
                    finalS = Math.min(0.9, bs * 1.25);
                    // Guaranteed minimum brightness for readability
                    finalV = Math.min(0.95, Math.max(0.7, bv + 0.2));
                    hasColor = true;
                }
            }

            if (!hasColor) {
                // Fallback for monochrome / black and white images
                var avgR = totalR / count;
                var avgG = totalG / count;
                var avgB = totalB / count;

                var fMax = Math.max(avgR, avgG, avgB), fMin = Math.min(avgR, avgG, avgB);
                var fh = 0, fs = 0, fv = fMax, fd = fMax - fMin;
                fs = (fMax === 0) ? 0 : fd / fMax;
                if (fMax !== fMin) {
                    if      (fMax === avgR) fh = (avgG - avgB) / fd + (avgG < avgB ? 6 : 0);
                    else if (fMax === avgG) fh = (avgB - avgR) / fd + 2;
                    else                    fh = (avgR - avgG) / fd + 4;
                    fh /= 6;
                }

                finalH = fh;
                finalS = fs; // Keep low/zero saturation for true monochrome
                finalV = Math.min(0.95, Math.max(0.7, fv + 0.1)); // Ensure readable brightness
            }

            MediaColors.accentColor = Qt.hsva(finalH, finalS, finalV, 1)
        }
    }

    Connections {
        target:  mediaBox.player
        enabled: mediaBox.player !== null
        function onTrackArtUrlChanged() { colorExtractor.refresh() }
        function onTrackTitleChanged()  { colorExtractor.refresh() }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // WALLPAPER BASE
    // Se carga una sola vez. Cuando termina (o falla) arranca la animación
    // de fade-in (fadeInAnim) y el timer que revela el blur del fondo.
    // ─────────────────────────────────────────────────────────────────────────
    Image {
        id: wallpaper
        source: root.context.wallpaperPath
        fillMode: Image.PreserveAspectCrop
        smooth: true
        asynchronous: false

        readonly property real _imgW: sourceSize.width  > 0
            ? sourceSize.width  : (implicitWidth  > 0 ? implicitWidth  : 0)
        readonly property real _imgH: sourceSize.height > 0
            ? sourceSize.height : (implicitHeight > 0 ? implicitHeight : 0)

        readonly property real _minScale: {
            if (_imgW <= 0 || _imgH <= 0) return 1
            return Math.max(root.width / _imgW, root.height / _imgH)
        }
        readonly property real _zoomMul: root.isParallaxEnabled
            ? (WallpaperConfig.zoomPercent / 100.0) : 1.0
        readonly property real _parallaxFactor: root.isParallaxEnabled ? 1.1 : 1.0
        readonly property real _finalScale: _minScale * _zoomMul * _parallaxFactor

        width:  _imgW > 0 ? _imgW * _finalScale : root.width  * 1.1
        height: _imgH > 0 ? _imgH * _finalScale : root.height * 1.1

        property bool useVertical: {
            if (!root.isParallaxEnabled) return false
            if (WallpaperConfig.autoVertical) {
                return _imgW > 0 && _imgH > _imgW
            }
            return WallpaperConfig.direction === "vertical"
        }

        readonly property real _totalPxX: Math.max(0, width  - root.width)
        readonly property real _totalPxY: Math.max(0, height - root.height)

        readonly property real _centerX: -(width - root.width) / 2
        readonly property real _centerY: -(height - root.height) / 2

        property real _parX: {
            if (!root.isParallaxEnabled || useVertical) return 0
            var sign = WallpaperConfig.reverseDirection ? 1 : -1
            return sign * root.workspaceFrac
        }
        property real _parY: {
            if (!root.isParallaxEnabled || !useVertical) return 0
            var sign = WallpaperConfig.reverseDirection ? 1 : -1
            return sign * root.workspaceFrac
        }

        x: _centerX + _parX * _totalPxX
        y: _centerY + _parY * _totalPxY
    }

    // Fallback: si wallpaperPath llega vacío y el wallpaper nunca emite
    // onStatusChanged, este timer fuerza el fade-in igual.
    Timer {
        interval: 300
        running: true
        repeat: false
        onTriggered: { if (root.opacity === 0) fadeInAnim.start() }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // BLUR DEL FONDO (máscara + efecto)
    // blurMask: Item invisible con layer.enabled. Sus hijos en blanco definen
    //           las zonas donde aparece el blur (actualmente vacío — sin zonas).
    // blurOverlay: MultiEffect que usa wallpaper como fuente y blurMask como
    //              máscara de recorte. Solo muestra blur donde blurMask es blanco.
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: blurMask
        anchors.fill: parent
        visible: false          // nunca se renderiza directamente
        layer.enabled: true
        layer.smooth: true
    }

    MultiEffect {
        id: blurOverlay
        anchors.fill: parent
        source: wallpaper
        blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
        blur: 1.0
        blurMax: HyprlandConfig.quickshellBlurMax
        maskEnabled: true
        maskSource: blurMask
        maskThresholdMin: 0.45
        maskSpreadAtMin: 1
        opacity: 1
    }

    // Pequeño retardo para que el wallpaper se vea antes de que aparezca el blur
    Timer {
        id: blurRevealTimer
        interval: 250
        running: false
        repeat: false
        onTriggered: blurFadeIn.start()
    }

    // ─────────────────────────────────────────────────────────────────────────
    // CUADRADO PRINCIPAL — reloj + contraseña
    // Se oculta con fade cuando mediaExpanded = true.
    // Tamaño: 600×370px, centrado en pantalla.
    // Estructura: capa blur (ClippingRectangle) + capa color encima.
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: box
        anchors.centerIn: parent
        width: 600
        height: 370
        layer.enabled: true

        // Desaparece con fade cuando se abre el reproductor
        opacity: root.mediaExpanded ? 0 : 1
        Behavior on opacity {
            enabled: !GamemodeService.gamemodeActive
             NumberAnimation { duration: 350; easing.type: Easing.OutCubic } }

        // Capa 1 — wallpaper blureado recortado con esquinas redondeadas.
        // ClippingRectangle es de Quickshell.Widgets y respeta el radius al recortar,
        // a diferencia de Rectangle+clip:true que solo recorta al bounding box.
        // La Image dentro se posiciona offset negativo para que los píxeles coincidan
        // exactamente con el wallpaper base (simulando que es la misma imagen).
        ClippingRectangle {
            anchors.fill: parent
            radius: 20
            color: "transparent"
            Image {
                source: root.context.wallpaperPath
                fillMode: Image.PreserveAspectCrop
                smooth: true
                // Offset para alinear píxeles con el wallpaper base
                x: wallpaper.x - box.x
                y: wallpaper.y - box.y
                width:  wallpaper.width
                height: wallpaper.height
                layer.enabled: !GamemodeService.gamemodeActive && HyprlandConfig.blurEnabled
                layer.effect: MultiEffect {
                    blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                    blur: 1.0
                    blurMax: HyprlandConfig.quickshellBlurMax
                }
            }
        }

        // Capa 2 — color semitransparente encima del blur
        Rectangle {
            anchors.fill: parent
            radius: 20
            // Theme.surface + un poco más de brillo, opacidad 0.5
            color: Qt.hsva(Theme.surface.hsvHue,
                           Math.min(1, Theme.surface.hsvSaturation),
                           Math.min(1, Theme.surface.hsvValue + 0.1),
                           0.5)
            // color: "transparent"
        }

        // ── RELOJ ANIMADO (dígitos tipo split-flap / reel) ─────────────────
        // Cada dígito es un slot con clip que anima la transición vertical
        // cuando cambia el valor. El colon pulsa suavemente con los segundos.
        //
        // Componentes:
        //   - clock (Item): contenedor general, mantiene id + anchors originales
        //   - clockRow (Row): los 4 dígitos + colon, centrados horizontalmente
        //   - Cada dígito: Item con clip, dos Text (outgoing y incoming),
        //     animados con SequentialAnimation al detectar cambio de valor.
        //
        // La fecha (dateText) sigue anclada a clock.bottom sin cambios.
        Item {
            id: clock
            property var date: new Date()

            // Los 4 dígitos individuales del reloj
            property string h1: {
                const h = date.getHours().toString().padStart(2, "0")
                return h[0]
            }
            property string h2: {
                const h = date.getHours().toString().padStart(2, "0")
                return h[1]
            }
            property string m1: {
                const m = date.getMinutes().toString().padStart(2, "0")
                return m[0]
            }
            property string m2: {
                const m = date.getMinutes().toString().padStart(2, "0")
                return m[1]
            }

            width: parent.width
            height: clockRow.height
            clip: true
            anchors.top: parent.top
            anchors.topMargin: parent.height * 0.01   // ← margen superior del reloj
            z: 2

            Timer {
                id: clockTimer
                running: true; repeat: true; interval: 1000
                onTriggered: clock.date = new Date()
            }

            // ── Helper: componente reutilizable para un solo dígito animado ──
            // Cada instancia recibe `digit` (string "0"-"9").
            // Cuando `digit` cambia:
            //   1. El texto actual (currentText) desliza hacia abajo + fade out
            //   2. El texto nuevo (incomingText) desliza desde arriba + fade in
            //   3. Al terminar se intercambian roles y se resetea.
            //
            // staggerDelay: retardo en ms para crear efecto cascada entre dígitos
            component ClockDigit: Item {
                id: digitRoot
                property string digit: "0"
                property int staggerDelay: 0

                // Ancho dinámico basado en el dígito actual ("1" es más
                // angosto que "8", etc.). La altura es fija basada en "0".
                width: currentText.implicitWidth
                height: heightRef.implicitHeight
                clip: true

                Behavior on width {
                    enabled: !GamemodeService.gamemodeActive
                    
                    NumberAnimation { duration: 350; easing.type: Easing.OutCubic }
                }

                // Solo para medir la altura (siempre la del "0")
                Text {
                    id: heightRef
                    text: "0"
                    visible: false
                    font.pointSize: 150
                    font.family: Theme.fontFamilyDisplay
                    renderType: Text.NativeRendering
                }

                // ── Texto actual (visible en reposo) ──
                // SIN binding a digitRoot.digit — se maneja de forma imperativa
                // para que conserve el valor viejo durante la animación.
                Text {
                    id: currentText
                    text: ""  // se setea en Component.onCompleted
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 0
                    font.pointSize: 150
                    font.family: Theme.fontFamilyDisplay
                    color: Theme.text
                    renderType: Text.NativeRendering
                    opacity: 1
                }

                // ── Texto entrante (empieza arriba, fuera de clip) ──
                // SIN binding — se setea en onDigitChanged antes de animar.
                Text {
                    id: incomingText
                    text: ""
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: -digitRoot.height  // arriba, fuera de vista
                    font.pointSize: 150
                    font.family: Theme.fontFamilyDisplay
                    color: Theme.text
                    renderType: Text.NativeRendering
                    opacity: 0
                }

                // Valor inicial: sin animación, solo mostrar el dígito
                Component.onCompleted: {
                    currentText.text = digit
                }

                // Almacena el dígito anterior para detectar cambios
                property string _prevDigit: digit

                onDigitChanged: {
                    if (_prevDigit !== digit) {
                        // Asegurar que currentText muestra el valor VIEJO
                        // (por si QML rompió el valor con un reload)
                        currentText.text = _prevDigit
                        // El incomingText muestra el valor NUEVO
                        incomingText.text = digit
                        slideAnim.start()
                        _prevDigit = digit
                    }
                }

                // ── Animación de transición ──
                // Fase 1: pausa (stagger)
                // Fase 2: ambos textos se mueven simultáneamente
                //         - currentText: 0 → +height (sale por abajo, shrink + fade out)
                //         - incomingText: -height → 0 (entra desde arriba, grow + fade in)
                // Fase 3: ScriptAction resetea posiciones y sincroniza texto
                SequentialAnimation {
                    id: slideAnim

                    PauseAnimation { duration: digitRoot.staggerDelay }

                    ParallelAnimation {
                        // currentText sale hacia abajo
                        NumberAnimation {
                            target: currentText; property: "y"
                            from: 0; to: digitRoot.height * 0.6
                            duration: 400
                            easing.type: Easing.InCubic
                        }
                        NumberAnimation {
                            target: currentText; property: "opacity"
                            from: 1; to: 0
                            duration: 350
                            easing.type: Easing.InQuad
                        }
                        // Scale down más notorio al salir
                        NumberAnimation {
                            target: currentText; property: "scale"
                            from: 1; to: 0.7
                            duration: 400
                            easing.type: Easing.InCubic
                        }

                        // incomingText entra desde arriba
                        NumberAnimation {
                            target: incomingText; property: "y"
                            from: -digitRoot.height * 0.6; to: 0
                            duration: 400
                            easing.type: Easing.OutCubic
                        }
                        NumberAnimation {
                            target: incomingText; property: "opacity"
                            from: 0; to: 1
                            duration: 350
                            easing.type: Easing.OutQuad
                        }
                        // Scale up del entrante (de pequeño a normal)
                        NumberAnimation {
                            target: incomingText; property: "scale"
                            from: 1.15; to: 1.0
                            duration: 400
                            easing.type: Easing.OutCubic
                        }
                    }

                    // Reset: el incoming se convierte en el current
                    ScriptAction {
                        script: {
                            currentText.text = digitRoot.digit
                            currentText.y = 0
                            currentText.opacity = 1
                            currentText.scale = 1
                            incomingText.y = -digitRoot.height
                            incomingText.opacity = 0
                            incomingText.scale = 1.15
                        }
                    }
                }
            }

            // ── Layout del reloj: H1 H2 : M1 M2 ──
            Row {
                id: clockRow
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: -12

                ClockDigit {
                    digit: clock.h1
                    staggerDelay: 0
                }
                ClockDigit {
                    digit: clock.h2
                    staggerDelay: 50
                }

                // ── Colon estático ──
                Text {
                    id: colonText
                    text: ":"
                    font.pointSize: 150
                    font.family: Theme.fontFamilyDisplay
                    color: Theme.text
                    renderType: Text.NativeRendering
                }

                ClockDigit {
                    digit: clock.m1
                    staggerDelay: 100
                }
                ClockDigit {
                    digit: clock.m2
                    staggerDelay: 150
                }
            }
        }

        // ── FECHA ────────────────────────────────────────────────────────────
        Text {
            id: dateText
            property var date: clock.date      // se actualiza junto con el reloj
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            anchors.top: clock.bottom
            anchors.topMargin: -32             // ← separación entre reloj y fecha
            z: 2
            font.pointSize: 18
            font.family: Theme.fontFamily
            color: Theme.text
            opacity: 0.75
            text: {
                const days   = I18n.tArr("common.calendar.days_long")
                const months = I18n.tArr("common.calendar.months_long")
                const of     = I18n.t("common.calendar.of", "de")
                const d = this.date
                const dayStr   = days[d.getDay()]     || d.toLocaleDateString(Qt.locale(), "dddd")
                const monthStr = months[d.getMonth()] || d.toLocaleDateString(Qt.locale(), "MMMM")
                return dayStr + " " + d.getDate() + " " + of + " " + monthStr
            }
        }

        // ── CAMPO DE CONTRASEÑA + BOTÓN UNLOCK ───────────────────────────────
        ColumnLayout {
            id: passwordArea
            spacing: 8
            anchors {
                horizontalCenter: parent.horizontalCenter
                bottom: parent.bottom
                bottomMargin: parent.height * 0.05   // ← margen inferior
            }

            RowLayout {
                id: passwordRow
                layer.enabled: true
                layer.smooth: true
                spacing: 0
                clip: true

                // Rectángulo izquierdo de la píldora — contiene el input
                Rectangle {
                    implicitWidth: 400
                    implicitHeight: 42
                    radius: 100
                    topRightRadius: 0
                    bottomRightRadius: 0
                    color: Qt.hsva(Theme.surface.hsvHue,
                                   Theme.surface.hsvSaturation,
                                   Theme.surface.hsvValue + 0.1,
                                   0.75)
                    clip: true

                    // Placeholder visible cuando el TextInput está vacío
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        visible: passwordBox.text === ""
                        text: I18n.t("common.auth.password_placeholder")
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                                       Theme.text.hsvValue, 0.35)
                        font { family: Theme.fontFamily; pixelSize: 14 }
                    }

                    // TextInput invisible — tiene opacity:0 pero sí recibe el foco
                    // y captura las teclas normalmente. Los puntos animados debajo
                    // son los que muestran visualmente la contraseña.
                    TextInput {
                        id: passwordBox
                        property int  prevLength: 0     // longitud anterior, para detectar si se añadió caracter
                        property bool capsLockOn: false // estado inferido de Caps Lock

                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left:           parent.left
                        anchors.leftMargin:     12
                        anchors.right:          parent.right
                        anchors.rightMargin:    12
                        echoMode: TextInput.Password
                        opacity: 0          // invisible pero funcional
                        color: Theme.text
                        focus: true
                        enabled: !root.context.unlockInProgress
                        selectionColor: Qt.hsva(Theme.accent.hsvHue,
                                                Theme.accent.hsvSaturation,
                                                Theme.accent.hsvValue, 0.5)

                        onTextChanged: {
                            root.context.currentText = this.text
                            // Cerrar reproductor expandido al empezar a escribir
                            if (this.text.length === 1 && root.mediaExpanded)
                                root.mediaExpanded = false
                            Qt.callLater(function() { prevLength = text.length })
                        }
                        onAccepted: root.context.tryUnlock()

                        // Inferir Caps Lock por el carácter resultante:
                        // mayúscula sin Shift = caps on / minúscula = caps off.
                        // Más robusto que togglear al presionar CapsLock porque
                        // no se puede desincronizar entre Enter y la siguiente tecla.
                        Keys.onPressed: (event) => {
                            // ESC cierra el reproductor expandido
                            if (event.key === Qt.Key_Escape && root.mediaExpanded) {
                                root.mediaExpanded = false
                                event.accepted = true
                                return
                            }
                            // Inferir Caps Lock
                            if (event.text.length === 1) {
                                const ch = event.text
                                const isLetter = ch.toLowerCase() !== ch.toUpperCase()
                                if (isLetter) {
                                    const shifted = !!(event.modifiers & Qt.ShiftModifier)
                                    const upper   = ch === ch.toUpperCase()
                                    capsLockOn = shifted ? !upper : upper
                                }
                            }
                        }

                        font { family: Theme.fontFamily; pixelSize: 14 }

                        Connections {
                            target: root.context
                            function onCurrentTextChanged() {
                                passwordBox.text = root.context.currentText
                            }
                        }
                    }

                    // ── PUNTOS ANIMADOS ───────────────────────────────────────
                    // Un Rectangle de 12px por cada carácter.
                    // isNew detecta si es el punto recién añadido (índice = largo-1
                    // Y el largo creció). Solo ese anima de scale 0→1 con OutBack.
                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 3
                        visible: passwordBox.text.length > 0

                        Repeater {
                            model: passwordBox.text.length
                            delegate: Rectangle {
                                id: dot
                                readonly property bool isNew:
                                    index === passwordBox.text.length - 1 &&
                                    passwordBox.text.length > passwordBox.prevLength

                                width: 12; height: 12; radius: 6
                                color: Theme.text
                                scale: isNew ? 0 : 1    // empieza en 0 si es nuevo

                                Component.onCompleted: { if (isNew) dotAnim.start() }

                                NumberAnimation {
                                    id: dotAnim
                                    target: dot; property: "scale"
                                    from: 0; to: 1; duration: 220
                                    easing.type: Easing.OutBack
                                    easing.overshoot: 2.5   // ← fuerza del rebote
                                }
                            }
                        }
                    }
                }

                // Rectángulo derecho de la píldora — botón de enviar
                Rectangle {
                    implicitWidth: 40
                    implicitHeight: 42
                    radius: 100
                    topLeftRadius: 0
                    bottomLeftRadius: 0
                    opacity: 1
                    enabled: !root.context.unlockInProgress && root.context.currentText !== ""
                    color: Qt.hsva(Theme.surface.hsvHue,
                                   Theme.surface.hsvSaturation,
                                   Theme.surface.hsvValue + 0.1,
                                   0.75)

                    Image {
                        id: send
                        source: Theme.iconsPath + "send.svg"
                        anchors.centerIn: parent
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1
                            // Más brillante cuando está habilitado, más oscuro si no
                            colorizationColor: enabled
                                ? Qt.hsva(Theme.color1.hsvHue, Theme.color1.hsvSaturation, Theme.color1.hsvValue + 0.2, 1)
                                : Qt.hsva(Theme.color1.hsvHue, Theme.color1.hsvSaturation, Theme.color1.hsvValue - 0.2, 1)
                        }
                    }

                    HoverHandler { id: unlockHov }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.context.tryUnlock()
                    }
                }
            }

            // ── MENSAJES DE ESTADO ────────────────────────────────────────────
            // Cada mensaje está dentro de un Item con tamaño fijo (el del texto
            // cuando es visible). Así al mostrarse/ocultarse no mueven el layout.
            ColumnLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: 4

                // Error: contraseña incorrecta + shake horizontal
                Item {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth:  errorText.implicitWidth
                    Layout.preferredHeight: errorText.implicitHeight

                    Text {
                        id: errorText
                        visible: root.context.showFailure
                        text: I18n.t("common.auth.password_wrong")
                        color: Theme.color15
                        font { family: Theme.fontFamily; pixelSize: 13 }
                        onVisibleChanged: { if (visible) shakeAnim.start() }

                        // Shake: usa transform Translate en X para no romper el layout.
                        // Oscila con amplitud decreciente: ±10 → ±8 → ±4 → 0
                        SequentialAnimation {
                            id: shakeAnim
                            NumberAnimation { target: shakeTx; property: "x"; to: -10; duration: 50; easing.type: Easing.OutQuad }
                            NumberAnimation { target: shakeTx; property: "x"; to:  10; duration: 50; easing.type: Easing.InOutQuad }
                            NumberAnimation { target: shakeTx; property: "x"; to:  -8; duration: 50; easing.type: Easing.InOutQuad }
                            NumberAnimation { target: shakeTx; property: "x"; to:   8; duration: 50; easing.type: Easing.InOutQuad }
                            NumberAnimation { target: shakeTx; property: "x"; to:  -4; duration: 40; easing.type: Easing.InOutQuad }
                            NumberAnimation { target: shakeTx; property: "x"; to:   0; duration: 40; easing.type: Easing.InQuad }
                        }
                        transform: Translate { id: shakeTx; x: 0 }
                    }
                }

                // Aviso de Caps Lock
                Item {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.preferredWidth:  capsText.implicitWidth
                    Layout.preferredHeight: capsText.implicitHeight
                    Text {
                        id: capsText
                        visible: passwordBox.capsLockOn
                        text: I18n.t("lockscreen.capslock_on")
                        color: Theme.color15
                        font { family: Theme.fontFamily; pixelSize: 13 }
                    }
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // WIDGET COMPACTO DE MEDIA (MPRIS)
    // Aparece debajo del box principal cuando hay un reproductor activo.
    // Al hacer click se activa mediaExpanded y este widget desaparece con fade.
    // La portada real la maneja floatingCover (más abajo), este widget solo
    // muestra la portada cuando no hay animación en curso (opacity 0 al animar).
    //
    // Prioridad de reproductor:
    //   1° Playing (con o sin cover)  →  2° solo cover  →  3° primero disponible
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: mediaBox

        property MprisPlayer player: MediaPrefs.pick(Mpris.players.values)

        visible: player !== null
        // Se oculta tanto cuando se expande como cuando floatingCover está animando
        opacity: (player !== null && !root.mediaExpanded) ? 1 : 0

        onPlayerChanged: {
            // Resetear marquees al cambiar de reproductor
            titleClip.offset  = 0
            artistClip.offset = 0
        }

        Behavior on opacity {
            enabled: !GamemodeService.gamemodeActive
             NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }

        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: box.bottom
        anchors.topMargin: 100      // ← separación entre box y widget compacto
        width: 600
        height: 90
        layer.enabled: true

        // Fondo blur del widget compacto
        ClippingRectangle {
            anchors.fill: parent
            radius: 16
            color: "transparent"
            Image {
                source: root.context.wallpaperPath
                fillMode: Image.PreserveAspectCrop
                smooth: true
                // Offset para alinear píxeles con el wallpaper base
                x: wallpaper.x - mediaBox.x
                y: wallpaper.y - mediaBox.y
                width:  wallpaper.width
                height: wallpaper.height
                layer.enabled: !GamemodeService.gamemodeActive && HyprlandConfig.blurEnabled
                layer.effect: MultiEffect {
                    blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                    blur: 1.0
                    blurMax: HyprlandConfig.quickshellBlurMax
                }
            }
        }

        // Fondo color del widget compacto
        Rectangle {
            anchors.fill: parent
            radius: 16
            color: Qt.hsva(Theme.surface.hsvHue,
                           Math.min(1, Theme.surface.hsvSaturation),
                           Math.min(1, Theme.surface.hsvValue + 0.1),
                           0.5)
            // color: "transparent"
        }

        // Contenido del widget compacto
        RowLayout {
            anchors { fill: parent; leftMargin: 14; rightMargin: 14; topMargin: 10; bottomMargin: 10 }
            spacing: 14
            z: 2

            // ── PORTADA COMPACTA (60×60) ──────────────────────────────────────
            // Se vuelve invisible (opacity 0, conserva espacio) mientras
            // floatingCover hace la transición animada entre compacto y expandido.
            ClippingRectangle {
                width: 60; height: 60; radius: 10
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation,
                               Theme.surface.hsvValue, 0.5)
                Layout.alignment: Qt.AlignVCenter
                opacity: 0
            }

            // ── TÍTULO Y ARTISTA (con marquee) ────────────────────────────────
            // Marquee: Item con clip:true + dos copias del Text (A y B).
            // Ambas comparten el mismo offset que avanza de 0 → -stride.
            // stride = ancho del texto + gap. Cuando A sale por la izquierda,
            // B entra desde la derecha (siempre en x = offset + stride).
            // El loop es invisible porque el ciclo completo equivale a un stride.
            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2

                // Título marquee
                Item {
                    id: titleClip
                    Layout.fillWidth: true
                    height: titleA.implicitHeight
                    clip: true
                    readonly property bool overflows: titleA.implicitWidth > titleClip.width
                    readonly property real gap:    48   // ← separación entre copias
                    readonly property real stride: titleA.implicitWidth + gap
                    property real offset: 0

                    SequentialAnimation on offset {
                        running: titleClip.overflows
                        loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                        PauseAnimation { duration: 1500 }    // ← pausa antes de deslizar
                        NumberAnimation {
                            from: 0; to: -titleClip.stride
                            duration: titleClip.stride * 12  // ← velocidad: ms por px
                            easing.type: Easing.Linear
                        }
                    }
                    Text {
                        id: titleA
                        x: titleClip.offset
                        text: mediaBox.player ? (mediaBox.player.trackTitle || I18n.t("common.states.untitled")) : ""
                        color: Theme.text
                        font { pixelSize: 14; family: Theme.fontFamilyRounded }
                    }
                    Text {
                        x: titleClip.offset + titleClip.stride
                        visible: titleClip.overflows
                        text: titleA.text; color: titleA.color; font: titleA.font
                    }
                }

                // Artista marquee
                Item {
                    id: artistClip
                    Layout.fillWidth: true
                    height: artistA.implicitHeight
                    clip: true
                    readonly property bool overflows: artistA.implicitWidth > artistClip.width
                    readonly property real gap:    48
                    readonly property real stride: artistA.implicitWidth + gap
                    property real offset: 0

                    SequentialAnimation on offset {
                        running: artistClip.overflows
                        loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                        PauseAnimation { duration: 1500 }
                        NumberAnimation {
                            from: 0; to: -artistClip.stride
                            duration: artistClip.stride * 8
                            easing.type: Easing.Linear
                        }
                    }
                    Text {
                        id: artistA
                        x: artistClip.offset
                        text: mediaBox.player ? (mediaBox.player.trackArtist || "") : ""
                        color: Theme.text; opacity: 0.6
                        font { pixelSize: 12; family: Theme.fontFamilyRounded }
                    }
                    Text {
                        x: artistClip.offset + artistClip.stride
                        visible: artistClip.overflows
                        text: artistA.text; color: artistA.color
                        opacity: artistA.opacity; font: artistA.font
                    }
                }
            }

            // ── CONTROLES DEL WIDGET COMPACTO ────────────────────────────────
            // Compact NO usa colores de portada — solo Theme. Sin shuffle/repeat.
            RowLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 6

                Rectangle {
                    width: 40; height: 40; radius: 10
                    color: Theme.color2
                    Layout.alignment: Qt.AlignVCenter
                    Image {
                        anchors.centerIn: parent; source: Theme.iconsPath + "skip-back.svg"
                        width: 18; height: 18; layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1; colorizationColor: root.compactIconText }
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: if (mediaBox.player && mediaBox.player.canGoPrevious) mediaBox.player.previous()
                    }
                }

                Rectangle {
                    id: compactPlay
                    readonly property bool playing: mediaBox.player
                        && mediaBox.player.playbackState === MprisPlaybackState.Playing
                    width: 40; height: 40; radius: 10
                    color: Theme.color2
                    Layout.alignment: Qt.AlignVCenter
                    Image {
                        anchors.centerIn: parent
                        source: compactPlay.playing
                                ? Theme.iconsPath + "pause.svg" : Theme.iconsPath + "play.svg"
                        width: 18; height: 18; layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1; colorizationColor: root.compactIconText }
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: if (mediaBox.player && mediaBox.player.canTogglePlaying) mediaBox.player.togglePlaying()
                    }
                }

                Rectangle {
                    width: 40; height: 40; radius: 10
                    color: Theme.color2
                    Layout.alignment: Qt.AlignVCenter
                    Image {
                        anchors.centerIn: parent; source: Theme.iconsPath + "skip-forward.svg"
                        width: 18; height: 18; layer.enabled: true
                        layer.effect: MultiEffect { colorization: 1; colorizationColor: root.compactIconText }
                    }
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: if (mediaBox.player && mediaBox.player.canGoNext) mediaBox.player.next()
                    }
                }
            }
        }

        // Click en cualquier parte del widget compacto → expandir el reproductor
        TapHandler {
            enabled: !root.mediaExpanded
            onTapped: root.mediaExpanded = true
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 4 ZONAS DE CIERRE — rectángulos transparentes alrededor del panel expandido
    // Cuando mediaExpanded=true, cubren exactamente el área fuera del panel.
    // TapHandler en cada uno cierra el reproductor.
    // z:5 igual que el blur de fondo (están encima del wallpaper, debajo del panel).
    // ─────────────────────────────────────────────────────────────────────────
    Rectangle {
        // Zona ARRIBA del panel
        visible: root.mediaExpanded; z: 5; color: "transparent"
        x: 0; y: 0
        width: root.width; height: expandedPanel.y
        TapHandler { onTapped: root.mediaExpanded = false }
    }
    Rectangle {
        // Zona ABAJO del panel
        visible: root.mediaExpanded; z: 5; color: "transparent"
        x: 0; y: expandedPanel.y + expandedPanel.height
        width: root.width; height: root.height - (expandedPanel.y + expandedPanel.height)
        TapHandler { onTapped: root.mediaExpanded = false }
    }
    Rectangle {
        // Zona IZQUIERDA del panel
        visible: root.mediaExpanded; z: 5; color: "transparent"
        x: 0; y: expandedPanel.y
        width: expandedPanel.x; height: expandedPanel.height
        TapHandler { onTapped: root.mediaExpanded = false }
    }
    Rectangle {
        // Zona DERECHA del panel
        visible: root.mediaExpanded; z: 5; color: "transparent"
        x: expandedPanel.x + expandedPanel.width; y: expandedPanel.y
        width: root.width - (expandedPanel.x + expandedPanel.width); height: expandedPanel.height
        TapHandler { onTapped: root.mediaExpanded = false }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // PANEL EXPANDIDO DEL REPRODUCTOR
    // z:6 para estar encima del blur de fondo y las zonas de cierre.
    //
    // Posición:
    //   compactX/Y = posición del widget compacto (donde arranca la animación)
    //   expandedX/Y = posición final al expandirse
    //   expandedY = centrado verticalmente respecto al box, desplazado -180px arriba
    //
    // No tiene Behavior en height — crece instantáneamente para que floatingCover
    // pueda ir directo al destino sin esperar que el panel termine de crecer.
    // Solo tiene Behavior en opacity (fade).
    //
    // Estructura interna:
    //   - ClippingRectangle con blur (fondo)
    //   - Rectangle con color semitransparente
    //   - TapHandler vacío que consume clicks (evita que pasen al blur de fondo)
    //   - ColumnLayout anclado al BOTTOM con: coverPlaceholder + título + artista + barra
    //   - RowLayout de controles anclado al bottom del panel
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: expandedPanel
        z: 6

        // Posición compacta: donde vive el widget mediaBox
        readonly property real compactX:  (root.width  - 600) / 2
        readonly property real compactY:  (root.height - 370) / 2 + 370 + 100

        // Posición expandida: centrado horizontalmente, desplazado hacia arriba
        readonly property real expandedX: (root.width  - 600) / 2
        readonly property real expandedY: (root.height - 810) / 2 - 30  // desplazado arriba

        x:      root.mediaExpanded ? expandedX : compactX
        y:      root.mediaExpanded ? expandedY : compactY
        width:  600
        height: root.mediaExpanded ? 810 : 90    // ← altura del panel expandido
        opacity: root.mediaExpanded ? 1 : 0
        visible: opacity > 0

        // Solo fade — sin animación de posición ni tamaño para que floatingCover
        // pueda ir directo al destino final sin ambigüedad.
        Behavior on opacity {
            enabled: !GamemodeService.gamemodeActive
             NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }

        // Fondo blur del panel expandido
        ClippingRectangle {
            anchors.fill: parent; radius: 20; color: "transparent"
            Image {
                source: root.context.wallpaperPath
                fillMode: Image.PreserveAspectCrop; smooth: true
                // Restar posición del panel para alinear con el wallpaper base
                x: wallpaper.x - expandedPanel.x
                y: wallpaper.y - expandedPanel.y
                width:  wallpaper.width
                height: wallpaper.height
                layer.enabled: !GamemodeService.gamemodeActive && HyprlandConfig.blurEnabled
                layer.effect: MultiEffect {
                    blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                    blur: 1.0
                    blurMax: HyprlandConfig.quickshellBlurMax
                }
            }
        }

        // Fondo color del panel expandido
        Rectangle {
            anchors.fill: parent; radius: 20
            color: Qt.hsva(Theme.surface.hsvHue,
                           Math.min(1, Theme.surface.hsvSaturation),
                           Math.min(1, Theme.surface.hsvValue + 0.1),
                           0.5)
        }

        // Consume todos los clicks adentro del panel para que no pasen al blur de fondo
        TapHandler { }

        // ── CONTENIDO: anclado al BOTTOM ─────────────────────────────────────
        // Anclado abajo para que la portada (coverPlaceholder) ocupe todo el
        // espacio superior disponible. bottomMargin=100 deja espacio a los controles.
        ColumnLayout {
            anchors {
                top:          parent.top
                bottom:       parent.bottom
                left:         parent.left
                right:        parent.right
                topMargin:    28           // ← igual que leftMargin/rightMargin
                bottomMargin: 100          // ← espacio para los controles de abajo
                leftMargin:   28
                rightMargin:  28
            }
            spacing: 4
            opacity: root.mediaExpanded ? 1 : 0
            Behavior on opacity {
                enabled: !GamemodeService.gamemodeActive
                 NumberAnimation { duration: 180 } }

            // Espacio reservado para floatingCover (panel 600 - 2×28 márgenes = 544)
            Item {
                id: coverPlaceholder
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth:  544    // ← ancho portada expandida
                Layout.preferredHeight: 544    // ← alto  portada expandida
                Layout.bottomMargin: 12        // ← separación portada → título
            }

            // Título con marquee — igual que en el widget compacto pero pixelSize 20
            Item {
                id: expandedTitleClip
                Layout.fillWidth: true
                height: expandedTitleA.implicitHeight
                clip: true
                readonly property bool overflows: expandedTitleA.implicitWidth > expandedTitleClip.width
                readonly property real gap:    64
                readonly property real stride: expandedTitleA.implicitWidth + gap
                property real offset: 0

                SequentialAnimation on offset {
                    running: expandedTitleClip.overflows && root.mediaExpanded
                    loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                    PauseAnimation { duration: 1500 }
                    NumberAnimation { from: 0; to: -expandedTitleClip.stride;
                                      duration: expandedTitleClip.stride * 10; easing.type: Easing.Linear }
                }
                Text {
                    id: expandedTitleA
                    x: expandedTitleClip.overflows ? expandedTitleClip.offset : (expandedTitleClip.width - implicitWidth) / 2
                    text: mediaBox.player ? (mediaBox.player.trackTitle || I18n.t("common.states.untitled")) : ""
                    color: Theme.text
                    font { pixelSize: 20; bold: true; family: Theme.fontFamilyRounded }
                    onTextChanged: expandedTitleClip.offset = 0   // resetear marquee al cambiar canción
                }
                Text {
                    x: expandedTitleClip.overflows ? expandedTitleClip.offset : (expandedTitleClip.width - implicitWidth) / 2 + expandedTitleClip.stride
                    visible: expandedTitleClip.overflows
                    text: expandedTitleA.text; color: expandedTitleA.color; font: expandedTitleA.font
                }
            }

            // Artista
            Text {
                Layout.fillWidth: true
                text: mediaBox.player ? (mediaBox.player.trackArtist || "") : ""
                color: Theme.text; opacity: 0.6
                font { pixelSize: 14; family: Theme.fontFamilyRounded }
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
            }

            // ── BARRA DE PROGRESO + TIEMPOS ───────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6

                Item {
                    id: progressBar
                    Layout.fillWidth: true
                    height: 20                  // ← alto del slider (hit area)

                    property real progress:     0
                    property real livePosition: 0
                    property real dragProgress: 0
                    readonly property bool dragging: scrubDrag.active
                    readonly property real prog: dragging ? dragProgress : progress

                    function updateProgress() {
                        if (!mediaBox.player || !mediaBox.player.lengthSupported ||
                                mediaBox.player.length <= 0) {
                            progress = 0; livePosition = 0; return
                        }
                        livePosition = mediaBox.player.position
                        progress = Math.max(0, Math.min(1, livePosition / mediaBox.player.length))
                    }

                    Timer {
                        running:  root.mediaExpanded && mediaBox.player !== null
                        interval: 500
                        repeat:   true
                        onTriggered: progressBar.updateProgress()
                        onRunningChanged: if (running) Qt.callLater(progressBar.updateProgress)
                    }
                    onVisibleChanged: if (visible) updateProgress()
                    Component.onCompleted: updateProgress()

                    Connections {
                        target: root
                        function onMediaExpandedChanged() {
                            if (root.mediaExpanded) Qt.callLater(progressBar.updateProgress)
                        }
                    }

                    // Riel de fondo — solo desde el final de la onda al thumb
                    Rectangle {
                        x: progressBar.prog * parent.width
                        width: Math.max(0, parent.width - x)
                        height: 6
                        anchors.verticalCenter: parent.verticalCenter
                        radius: 3
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.20)
                    }

                    // Riel de progreso (onda animada con color de portada)
                    WaveProgressBar {
                        width: Math.max(6, progressBar.prog * parent.width)
                        height: 14
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.mediaAccent
                        playing: mediaBox.player
                            && mediaBox.player.playbackState === MprisPlaybackState.Playing
                        dragging: scrubDrag.active
                        strokeWidth: 6
                        amplitudeMax: 2.5
                        Behavior on color {
                            enabled: !GamemodeService.gamemodeActive
                             ColorAnimation { duration: 300 } }
                    }

                    // Thumb 6×20
                    Rectangle {
                        id: scrubberDot
                        width: 6; height: 20; radius: 3
                        anchors.verticalCenter: parent.verticalCenter
                        x: progressBar.prog * progressBar.width - 3
                        color: root.mediaAccent
                        Behavior on color {
                            enabled: !GamemodeService.gamemodeActive
                             ColorAnimation { duration: 300 } }
                        scale: scrubDrag.active ? 1.25 : 1
                        Behavior on scale {
                            enabled: !GamemodeService.gamemodeActive
                             NumberAnimation { duration: 100 } }

                        DragHandler {
                            id: scrubDrag
                            target: null
                            xAxis.enabled: true; yAxis.enabled: false
                            onActiveChanged: {
                                if (active) {
                                    progressBar.dragProgress = progressBar.progress
                                } else if (mediaBox.player) {
                                    mediaBox.player.position = progressBar.dragProgress * mediaBox.player.length
                                    progressBar.updateProgress()
                                }
                            }
                            onCentroidChanged: {
                                if (active) {
                                    var tx = centroid.position.x + scrubberDot.x + 3
                                    progressBar.dragProgress = Math.max(0, Math.min(1, tx / progressBar.width))
                                }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent; acceptedButtons: Qt.NoButton
                            cursorShape: Qt.SizeHorCursor
                        }
                    }

                    // Click directo en el riel → seek
                    MouseArea {
                        anchors.fill: parent
                        onClicked: (mouse) => {
                            if (mediaBox.player && mediaBox.player.lengthSupported) {
                                mediaBox.player.position =
                                    Math.max(0, Math.min(1, mouse.x / progressBar.width))
                                    * mediaBox.player.length
                                progressBar.updateProgress()
                            }
                        }
                    }
                }

                // Tiempos: posición actual (izquierda) y duración total (derecha)
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        // Usa livePosition (actualizado por timer) para que
                        // el número cambie en tiempo real
                        text: {
                            var s = Math.floor(progressBar.livePosition)
                            return Math.floor(s / 60) + ":" + (s % 60).toString().padStart(2, "0")
                        }
                        color: Theme.text; opacity: 0.55
                        font { pixelSize: 11; family: Theme.fontFamilyRounded }
                    }
                    Item { Layout.fillWidth: true }  // spacer
                    Text {
                        text: {
                            if (!mediaBox.player || !mediaBox.player.lengthSupported) return ""
                            var s = Math.floor(mediaBox.player.length)
                            return Math.floor(s / 60) + ":" + (s % 60).toString().padStart(2, "0")
                        }
                        color: Theme.text; opacity: 0.55
                        font { pixelSize: 11; family: Theme.fontFamilyRounded }
                    }
                }
            }
        }

        // ── CONTROLES DEL PANEL EXPANDIDO ────────────────────────────────────
        // Anclados al fondo del panel independientemente del ColumnLayout.
        // Botones más grandes que los del widget compacto.
        RowLayout {
            anchors {
                bottom:           parent.bottom
                bottomMargin:     24            // ← margen inferior de los controles
                horizontalCenter: parent.horizontalCenter
            }
            spacing: 16
            opacity: root.mediaExpanded ? 1 : 0
            Behavior on opacity {
                enabled: !GamemodeService.gamemodeActive
                 NumberAnimation { duration: 180 } }
            z: 2

            // ── Shuffle (más chico) ──────────────────────────────────────────
            Rectangle {
                id: expandedShuffle
                readonly property bool active: mediaBox.player && mediaBox.player.shuffle
                visible: mediaBox.player && mediaBox.player.shuffleSupported
                width: 44; height: 44; radius: 10
                Layout.alignment: Qt.AlignVCenter
                color: active
                    ? root.mediaAccent
                    : Qt.rgba(root.mediaAccent.r, root.mediaAccent.g, root.mediaAccent.b, 0.14)
                border.color: active
                    ? root.mediaAccent
                    : Qt.rgba(root.mediaAccent.r, root.mediaAccent.g, root.mediaAccent.b, 0.35)
                border.width: 1.5
                Behavior on color        {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 180 } }
                Behavior on border.color {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 180 } }
                Image {
                    anchors.centerIn: parent; source: Theme.iconsPath + "shuffle.svg"
                    width: 20; height: 20; layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: expandedShuffle.active ? root.mediaIconText : root.mediaAccent
                        Behavior on colorizationColor {
                            enabled: !GamemodeService.gamemodeActive
                             ColorAnimation { duration: 180 } }
                    }
                }
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: if (mediaBox.player && mediaBox.player.shuffleSupported)
                                  mediaBox.player.shuffle = !mediaBox.player.shuffle
                }
            }

            Rectangle {
                width: 56; height: 56; radius: 10
                color: root.mediaAccent
                Behavior on color {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 180 } }
                Image {
                    anchors.centerIn: parent; source: Theme.iconsPath + "skip-back.svg"
                    width: 24; height: 24; layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: root.mediaIconText
                        Behavior on colorizationColor {
                            enabled: !GamemodeService.gamemodeActive
                             ColorAnimation { duration: 180 } }
                    }
                }
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: if (mediaBox.player && mediaBox.player.canGoPrevious) mediaBox.player.previous() }
            }

            Rectangle {
                id: expandedPlay
                readonly property bool playing: mediaBox.player
                    && mediaBox.player.playbackState === MprisPlaybackState.Playing
                width: 56; height: 56; radius: 10
                color: root.mediaAccent
                Behavior on color {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 180 } }
                Image {
                    anchors.centerIn: parent
                    source: expandedPlay.playing
                            ? Theme.iconsPath + "pause.svg" : Theme.iconsPath + "play.svg"
                    width: 24; height: 24; layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: root.mediaIconText
                        Behavior on colorizationColor {
                            enabled: !GamemodeService.gamemodeActive
                             ColorAnimation { duration: 180 } }
                    }
                }
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: if (mediaBox.player && mediaBox.player.canTogglePlaying) mediaBox.player.togglePlaying() }
            }

            Rectangle {
                width: 56; height: 56; radius: 10
                color: root.mediaAccent
                Behavior on color {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 180 } }
                Image {
                    anchors.centerIn: parent; source: Theme.iconsPath + "skip-forward.svg"
                    width: 24; height: 24; layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: root.mediaIconText
                        Behavior on colorizationColor {
                            enabled: !GamemodeService.gamemodeActive
                             ColorAnimation { duration: 180 } }
                    }
                }
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; cursorShape: Qt.PointingHandCursor }
                TapHandler { onTapped: if (mediaBox.player && mediaBox.player.canGoNext) mediaBox.player.next() }
            }

            // ── Repeat (más chico) ───────────────────────────────────────────
            Rectangle {
                id: expandedRepeat
                readonly property bool active: mediaBox.player
                    && mediaBox.player.loopState !== MprisLoopState.None
                readonly property bool isTrack: mediaBox.player
                    && mediaBox.player.loopState === MprisLoopState.Track
                visible: mediaBox.player && mediaBox.player.loopSupported
                width: 44; height: 44; radius: 10
                Layout.alignment: Qt.AlignVCenter
                color: active
                    ? root.mediaAccent
                    : Qt.rgba(root.mediaAccent.r, root.mediaAccent.g, root.mediaAccent.b, 0.14)
                border.color: active
                    ? root.mediaAccent
                    : Qt.rgba(root.mediaAccent.r, root.mediaAccent.g, root.mediaAccent.b, 0.35)
                border.width: 1.5
                Behavior on color        {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 180 } }
                Behavior on border.color {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 180 } }
                Image {
                    anchors.centerIn: parent
                    source: expandedRepeat.isTrack
                            ? Theme.iconsPath + "repeat-one.svg"
                            : Theme.iconsPath + "repeat.svg"
                    width: 20; height: 20; layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: expandedRepeat.active ? root.mediaIconText : root.mediaAccent
                        Behavior on colorizationColor {
                            enabled: !GamemodeService.gamemodeActive
                             ColorAnimation { duration: 180 } }
                    }
                }
                MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: {
                        if (!mediaBox.player || !mediaBox.player.loopSupported) return
                        if (mediaBox.player.loopState === MprisLoopState.None)
                            mediaBox.player.loopState = MprisLoopState.Playlist
                        else if (mediaBox.player.loopState === MprisLoopState.Playlist)
                            mediaBox.player.loopState = MprisLoopState.Track
                        else
                            mediaBox.player.loopState = MprisLoopState.None
                    }
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // PORTADA FLOTANTE ANIMADA
    // z:7 para estar encima de todo.
    // Existe fuera de los paneles para poder interpolar libremente entre:
    //   - posición COMPACTA: dentro del widget mediaBox (60×60px)
    //   - posición EXPANDIDA: sobre el coverPlaceholder del panel (380×380px)
    //
    // Las coordenadas expandidas (eX, eY) se calculan a partir de la altura
    // FINAL del panel (780px, no la animada) para que la portada vaya directo
    // al destino sin "perseguir" al panel mientras crece.
    //
    // animating: true durante la transición de cierre (expandido→compacto).
    // Mientras es true, la portada compacta en mediaBox tiene opacity:0
    // para que no aparezcan dos portadas.
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: floatingCover
        z: 7
        visible: mediaBox.player !== null

        // true mientras está animando el regreso a posición compacta
        property bool animating: false

        // ── POSICIÓN COMPACTA ─────────────────────────────────────────────────
        readonly property real cX: mediaBox.x + 14                          // ← margen izquierdo del widget compacto
        readonly property real cY: mediaBox.y + (mediaBox.height - 60) / 2  // ← centrado vertical en el widget
        readonly property real cS: 60                                        // ← tamaño compacto en px

        // ── POSICIÓN EXPANDIDA ────────────────────────────────────────────────
        // eS: tamaño de la portada expandida (debe coincidir con coverPlaceholder)
        // eX: centrado horizontalmente en el panel
        // eY: calculado desde el fondo del panel hacia arriba sumando las alturas
        //     de los elementos debajo de la portada en el ColumnLayout
        readonly property real eS: 544     // ← tamaño expandido (== coverPlaceholder)
        readonly property real eX: expandedPanel.x + (expandedPanel.width - eS) / 2
        readonly property real eY: {
            var _ = expandedPanel.y    // fuerza reevaluación al mover el panel
            return coverPlaceholder.mapToItem(root, 0, 0).y
        }

        x:      root.mediaExpanded ? eX : cX
        y:      root.mediaExpanded ? eY : cY
        width:  root.mediaExpanded ? eS : cS
        height: root.mediaExpanded ? eS : cS

        // Detectar si está en medio de la animación de cierre
        onXChanged: checkAnimating()
        onYChanged: checkAnimating()
        function checkAnimating() {
            animating = !root.mediaExpanded && (Math.abs(x - cX) > 2 || Math.abs(y - cY) > 2)
        }

        // Saltar animación en el primer frame — así arranca en posición compacta
        // sin volar desde la esquina. Se activa después del primer ciclo de layout.
        property bool skipAnim: true
        opacity: 0

        NumberAnimation on opacity {
            id: coverFadeIn
            running: false
            from: 0; to: 1
            duration: 100
            easing.type: Easing.OutCubic
        }

        // Al completar: posicionar sin animar, luego habilitar transitions y hacer fade-in
        Component.onCompleted: {
            Qt.callLater(function() {
                skipAnim = false
                coverFadeTimer.start()
            })
        }

        Timer {
            id: coverFadeTimer
            interval: 500   // ← demora en ms antes de que aparezca la portada
            repeat: false
            onTriggered: coverFadeIn.start()
        }

        Behavior on x      { enabled: !GamemodeService.gamemodeActive && (!floatingCover.skipAnim); NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
        Behavior on y      { enabled: !GamemodeService.gamemodeActive && (!floatingCover.skipAnim); NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
        Behavior on width  { enabled: !GamemodeService.gamemodeActive && (!floatingCover.skipAnim); NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
        Behavior on height { enabled: !GamemodeService.gamemodeActive && (!floatingCover.skipAnim); NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }

        // ClippingRectangle para que la imagen respete el radius redondeado.
        // El radius cambia entre 10 (compacto) y 16 (expandido) con animación.
        // ── ACÁ METELE MANO A LA PORTADA ─────────────────────────────────────
        ClippingRectangle {
            anchors.fill: parent
            radius: root.mediaExpanded ? 16 : 10    // ← radio de las esquinas
            Behavior on radius {
                enabled: !GamemodeService.gamemodeActive
                 NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation,
                           Theme.surface.hsvValue, 0.5)

            // Imagen de la portada
            Image {
                anchors.fill: parent
                source: mediaBox.player ? (mediaBox.player.trackArtUrl || "") : ""
                fillMode: Image.PreserveAspectCrop
                smooth: true
                visible: source !== ""
            }

            // Ícono fallback si no hay portada (music-note.svg tintado con Theme.text)
            Image {
                anchors.centerIn: parent
                visible: !mediaBox.player || !mediaBox.player.trackArtUrl
                source: Theme.iconsPath + "music-note.svg"
                width:  parent.width * 0.4     // ← tamaño relativo del ícono fallback
                height: parent.width * 0.4
                opacity: 0.4
                layer.enabled: true
                layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.text }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // BOTONES DE ENERGÍA — esquina inferior derecha
    // Suspender / Reiniciar / Apagar. Se ocultan cuando el reproductor expandido
    // está abierto para no quedar debajo del panel (z menor).
    // ─────────────────────────────────────────────────────────────────────────
    Process { id: powerLogoutProc;  command: ["uwsm", "stop"]; running: false }
    Process { id: powerSuspendProc; command: ["systemctl", "suspend"];         running: false }
    Process { id: powerRebootProc;  command: ["systemctl", "reboot"];          running: false }
    Process { id: powerOffProc;     command: ["systemctl", "poweroff"];        running: false }
    // No-op para testeo: no ejecuta nada. Útil para probar la UI de
    // confirmación sin tirar el sistema.
    Process { id: powerTestProc;    command: ["true"];                          running: false }

    Row {
        id: powerButtons
        anchors.right:        parent.right
        anchors.bottom:       parent.bottom
        anchors.rightMargin:  24
        anchors.bottomMargin: 24
        spacing: 10
        z: confirmingIndex >= 0 ? 8 : 3

        // índice del botón que está en modo "confirmación" (-1 = ninguno)
        property int confirmingIndex: -1

        // _lastIdx guarda el valor anterior de confirmingIndex.
        // slideMode = true cuando cambiamos de un botón a otro
        // (ambos índices >= 0). En ese caso usamos confirmPopup para
        // el deslizamiento. Si es false, el tip per-button hace morph.
        property int _prevIdx: -1
        readonly property bool slideMode: _prevIdx >= 0 && confirmingIndex >= 0
        // Único punto de entrada para cambiar confirmingIndex.
        function setConfirming(newIdx) {
            _prevIdx = confirmingIndex
            confirmingIndex = newIdx
        }

        opacity: root.mediaExpanded ? 0 : 1
        visible: opacity > 0
        Behavior on opacity {
            enabled: !GamemodeService.gamemodeActive
             NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }

        Repeater {
            id: powerButtonsRepeater
            model: [
                { icon: "play.svg",     proc: powerTestProc,     labelKey: "lockscreen.power.logout"   },
                { icon: "logout.svg",   proc: powerLogoutProc,  labelKey: "lockscreen.power.logout"   },
                { icon: "suspend.svg",  proc: powerSuspendProc, labelKey: "lockscreen.power.suspend"  },
                { icon: "reboot.svg",   proc: powerRebootProc,  labelKey: "lockscreen.power.reboot"   },
                { icon: "shutdown.svg", proc: powerOffProc,     labelKey: "lockscreen.power.shutdown" }
            ]
            delegate: Item {
                id: btn
                required property var modelData
                required property int index
                width: 44; height: 44

                HoverHandler { id: powerHov }
                scale: powerHov.hovered ? 1.08 : 1
                Behavior on scale {
                    enabled: !GamemodeService.gamemodeActive
                     NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                // Capa blur — wallpaper recortado al rect del botón
                ClippingRectangle {
                    anchors.fill: parent
                    radius: 12
                    color: "transparent"
                    Image {
                        source: root.context.wallpaperPath
                        fillMode: Image.PreserveAspectCrop
                        smooth: true
                        x: wallpaper.x - (powerButtons.x + btn.x)
                        y: wallpaper.y - (powerButtons.y + btn.y)
                        width:  wallpaper.width
                        height: wallpaper.height
                        layer.enabled: !GamemodeService.gamemodeActive && HyprlandConfig.blurEnabled
                        layer.effect: MultiEffect {
                            blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                            blur: 1
                            blurMax: HyprlandConfig.quickshellBlurMax
                        }
                    }
                }

                // Capa color semitransparente
                Rectangle {
                    anchors.fill: parent
                    radius: 12
                    color: Qt.hsva(Theme.surface.hsvHue,
                                   Theme.surface.hsvSaturation,
                                   Theme.surface.hsvValue + 0.1,
                                   0.5)
                }

                Image {
                    anchors.centerIn: parent
                    source: Theme.iconsPath + btn.modelData.icon
                    width: 20; height: 20
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.text }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        // Si este botón ya tiene la confirmación abierta
                        // → segundo click = confirmar la acción.
                        if (powerButtons.confirmingIndex === index) {
                            btn.modelData.proc.running = true
                            powerButtons.setConfirming(-1)
                            return
                        }
                        // Si hay otra confirmación abierta
                        // → moverla a este botón (animación de desplazamiento).
                        if (powerButtons.confirmingIndex >= 0) {
                            powerButtons.setConfirming(index)
                            return
                        }
                        // Sin confirmación activa → abrir la de este botón.
                        powerButtons.setConfirming(index)
                    }
                }

                // ── TOOLTIP — aparece tras 600ms de hover ─────────────────
                Timer {
                    id: tipTimer
                    interval: 600
                    repeat: false
                    running: powerHov.hovered && powerButtons.confirmingIndex < 0
                    onTriggered: tip.shown = true
                }
                Connections {
                    target: powerHov
                    function onHoveredChanged() {
                        if (!powerHov.hovered) tip.shown = false
                    }
                }
                // Si se abre o se mueve una confirmación, ocultar TODOS los
                // tooltips de hover (este y los de los otros botones) para
                // que no aparezcan dos tooltips al mismo tiempo.
                Connections {
                    target: powerButtons
                    function onConfirmingIndexChanged() {
                        if (powerButtons.confirmingIndex >= 0) tip.shown = false
                    }
                }

                // Tooltip compartido: mismo fondo para hover y confirmación.
                // Si slideMode=false (primer apertura), el tip hace morph:
                // el fondo se agranda con SpringAnimation y el contenido
                // cambia de label a confirmación.
                // Si slideMode=true (ya había confirmación abierta), el tip
                // se queda en modo hover y el confirmPopup global desliza.
                Item {
                    id: tip
                    readonly property bool morphing: powerButtons.confirmingIndex === index && !powerButtons.slideMode
                    property bool shown: false
                    readonly property bool active: shown || morphing
                    anchors.bottom: parent.top
                    anchors.bottomMargin: 16

                    // Tamaño: chico para hover, grande para morph (confirm).
                    width:  morphing ? confirmCol.implicitWidth  + 32 : tipText.implicitWidth  + 16
                    height: morphing ? confirmCol.implicitHeight + 28 : tipText.implicitHeight + 16
                    opacity: active ? 1 : 0
                    visible: opacity > 0
                    z: 10

                    // x centrado en el botón, clampeado para no salir de pantalla.
                    readonly property real _centeredX: btn.width / 2 - width / 2
                    readonly property real _clampedX: {
                        var absL = powerButtons.x + btn.x + _centeredX
                        var absR = absL + width
                        var pad  = 12
                        if (absL < pad)      return _centeredX + (pad - absL)
                        if (absR > root.width - pad) return _centeredX - (absR - (root.width - pad))
                        return _centeredX
                    }
                    x: _clampedX

                    Behavior on width {
                        enabled: !GamemodeService.gamemodeActive
                        SpringAnimation { spring: 18; damping: 0.92; mass: 0.7 }
                    }
                    Behavior on height {
                        enabled: !GamemodeService.gamemodeActive
                        SpringAnimation { spring: 18; damping: 0.92; mass: 0.7 }
                    }
                    Behavior on opacity {
                        enabled: !GamemodeService.gamemodeActive
                         NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                    // ── FONDO BLUR — mismo Item, se agranda con el tip ──
                    ClippingRectangle {
                        anchors.fill: parent
                        radius: 8
                        color: "transparent"
                        Image {
                            source: root.context.wallpaperPath
                            fillMode: Image.PreserveAspectCrop
                            smooth: true
                            x: wallpaper.x - (powerButtons.x + btn.x + tip.x)
                            y: wallpaper.y - (powerButtons.y + btn.y + tip.y)
                            width:  wallpaper.width
                            height: wallpaper.height
                            layer.enabled: !GamemodeService.gamemodeActive && HyprlandConfig.blurEnabled
                            layer.effect: MultiEffect {
                                blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                                blur: 1
                                blurMax: HyprlandConfig.quickshellBlurMax
                            }
                        }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: 8
                        color: Qt.hsva(Theme.surface.hsvHue,
                                       Theme.surface.hsvSaturation,
                                       Theme.surface.hsvValue + 0.1,
                                       0.5)
                    }

                    // ── Triángulo indicador ▼ (apunta al botón) ──
                    Canvas {
                        width: 14; height: 10
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: -10
                        x: (btn.width / 2) - tip.x - width / 2
                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.reset()
                            ctx.beginPath()
                            ctx.moveTo(0, 0)
                            ctx.lineTo(width, 0)
                            ctx.lineTo(width / 2, height)
                            ctx.closePath()
                            ctx.fillStyle = Qt.hsva(Theme.surface.hsvHue,
                                                     Theme.surface.hsvSaturation,
                                                     Theme.surface.hsvValue + 0.1,
                                                     0.5)
                            ctx.fill()
                        }
                        Component.onCompleted: requestPaint()
                    }

                    // ── Contenido hover: solo nombre de la acción ──
                    Text {
                        id: tipText
                        visible: opacity > 0
                        opacity: tip.morphing ? 0 : 1
                        anchors.centerIn: parent
                        text: I18n.t(btn.modelData.labelKey)
                        color: Theme.text
                        font { family: Theme.fontFamily; pixelSize: 12 }
                        Behavior on opacity {
                            enabled: !GamemodeService.gamemodeActive
                             NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                    }

                    // ── Contenido confirmación: texto + botón Confirmar ──
                    ColumnLayout {
                        id: confirmCol
                        visible: opacity > 0
                        opacity: tip.morphing ? 1 : 0
                        anchors.centerIn: parent
                        spacing: 10
                        Behavior on opacity {
                            enabled: !GamemodeService.gamemodeActive
                             NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                        Text {
                            id: confirmText
                            Layout.alignment: Qt.AlignHCenter
                            text: I18n.t("lockscreen.power.confirm_title")
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: 12 }
                        }

                        Rectangle {
                            id: confirmBtn
                            Layout.alignment: Qt.AlignHCenter
                            implicitWidth: confirmBtnText.implicitWidth + 32
                            implicitHeight: 34
                            radius: 8
                            color: confirmMA.pressed
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.65)
                                : confirmHov.hovered
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                                    : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                            scale: confirmMA.pressed ? 0.94 : 1.0
                            Behavior on color {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 80 } }
                            Behavior on scale {
                                enabled: !GamemodeService.gamemodeActive
                                 NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                            HoverHandler { id: confirmHov }
                            Text {
                                id: confirmBtnText
                                anchors.centerIn: parent
                                text: I18n.t("lockscreen.power.confirm_button")
                                color: Theme.accent
                                font { pixelSize: 13; bold: true; family: Theme.fontFamily }
                            }
                            MouseArea {
                                id: confirmMA
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    btn.modelData.proc.running = true
                                    powerButtons.setConfirming(-1)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // POPUP DE CONFIRMACIÓN — contenedor único compartido por los 4 botones
    //
    // Vive como hijo del root Rectangle (NO del powerButtons Row) para que
    // su tamaño no influya en el layout del Row. Su x se anima con spring
    // hacia la posición del botón activo: al cambiar de botón, el popup
    // "se desliza" en lugar de aparecer y desaparecer.
    //
    // El clampX asegura que el popup nunca se sale del padding lateral de
    // la pantalla (importante para el botón de apagar, que está pegado a
    // la derecha).
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: confirmPopup
        readonly property int idx: powerButtons.confirmingIndex
        readonly property var targetBtn: idx >= 0
            ? powerButtonsRepeater.itemAt(idx)
            : null
        // targetX / targetY: centro del botón activo en coords del root.
        readonly property real targetX: targetBtn
            ? (powerButtons.x + targetBtn.x + targetBtn.width / 2)
            : 0
        readonly property real targetY: targetBtn
            ? (powerButtons.y + targetBtn.y)
            : 0
        // Guardar última posición válida para que al cerrar el popup
        // se encoja en el sitio del último botón y no vuele a x=0.
        property real _lastX: 0
        property real _lastY: 0
        onTargetXChanged: if (targetX > 0) _lastX = targetX
        onTargetYChanged: if (targetY > 0) _lastY = targetY
        readonly property real effX: idx >= 0 ? targetX : _lastX
        readonly property real effY: idx >= 0 ? targetY : _lastY

        readonly property real sidePadding: 12

        // Clamp horizontal: el popup nunca se sale del padding lateral.
        function clampX(rawX, w) {
            return Math.max(sidePadding,
                   Math.min(parent.width - w - sidePadding, rawX));
        }
        // x objetivo: centro del botón - width/2, clampeado.
        readonly property real desiredX: clampX(effX - width / 2, width)

        // x binding: durante el primer frame de un slide (_useOld=true)
        // usamos la posición VIEJA, después vuelve a effX (nueva) y el
        // Behavior on x se encarga de la animación.
        visible: opacity > 0
        opacity: (idx >= 0 && powerButtons.slideMode) ? 1 : 0
        z: 11

        // x NO tiene binding: lo asignamos imperativamente con slideTo() o
        // snapTo() según el caso. Esto evita el problema de que el binding
        // no cambie (y por tanto el Behavior on x no arranque) cuando el
        // popup ya está en la posición objetivo.
        width:  confirmPopupCol.implicitWidth + 32
        height: confirmPopupCol.implicitHeight + 28
        scale: powerButtons.slideMode ? 1 : 0
        transformOrigin: Item.Bottom

        // snapTo: asigna x/y instantáneamente sin animar. Usado en la
        // primera apertura (morph), donde el spring del scale + opacity
        // ya da la animación de entrada.
        function snapTo(centerX, centerY) {
            xAnim.stop()
            yAnim.stop()
            x = clampX(centerX - width / 2, width)
            y = centerY - height - 16
        }

        // slideTo: anima x/y con NumberAnimation desde el valor actual
        // hasta la posición del nuevo botón. Animación explícita para
        // garantizar que se dispare siempre, incluso si el from y el to
        // están muy cerca o si el popup ya estaba en el from.
        function slideTo(centerX, centerY) {
            xAnim.stop()
            yAnim.stop()
            var targetXRaw = centerX - width / 2
            xAnim.from = x
            xAnim.to   = clampX(targetXRaw, width)
            yAnim.from = y
            yAnim.to   = centerY - height - 16
            xAnim.restart()
            yAnim.restart()
        }

        NumberAnimation {
            id: xAnim
            target: confirmPopup
            property: "x"
            duration: 320
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            id: yAnim
            target: confirmPopup
            property: "y"
            duration: 320
            easing.type: Easing.OutCubic
        }

        // Reaccionar a cambios de confirmingIndex
        onIdxChanged: {
            if (idx < 0) return
            var newBtn = powerButtonsRepeater.itemAt(idx)
            if (!newBtn) return
            var newCenterX = powerButtons.x + newBtn.x + newBtn.width / 2
            var newCenterY = powerButtons.y + newBtn.y
            // ¿Veníamos de un slide (otro botón activo) o es primera apertura?
            var prevIdx = powerButtons._prevIdx
            if (prevIdx >= 0 && prevIdx !== idx) {
                // Slide: animar desde posición actual
                slideTo(newCenterX, newCenterY)
            } else {
                // Morph (primera apertura o mismo botón): snap
                snapTo(newCenterX, newCenterY)
            }
        }

        // skipAnim: el primer frame del slide no debe animar x/width/height
        // porque los valores aún no están listos.
        property bool skipAnim: true
        Component.onCompleted: {
            Qt.callLater(function() { skipAnim = false })
        }

        // y es asignado imperativamente por snapTo/slideTo.
        Behavior on opacity {
            enabled: !GamemodeService.gamemodeActive
             NumberAnimation { duration: 250; easing.type: Easing.OutCubic } }
        Behavior on scale {
            enabled: !GamemodeService.gamemodeActive
            SpringAnimation { spring: 18; damping: 0.92; mass: 0.7 }
        }

        // ── FONDO BLUR — recorte del wallpaper en la posición del popup ──
        ClippingRectangle {
            anchors.fill: parent
            radius: 8
            color: "transparent"
            Image {
                source: root.context.wallpaperPath
                fillMode: Image.PreserveAspectCrop
                smooth: true
                x: wallpaper.x - confirmPopup.x
                y: wallpaper.y - confirmPopup.y
                width:  wallpaper.width
                height: wallpaper.height
                layer.enabled: !GamemodeService.gamemodeActive && HyprlandConfig.blurEnabled
                layer.effect: MultiEffect {
                    blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                    blur: 1
                    blurMax: HyprlandConfig.quickshellBlurMax
                }
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: 8
            color: Qt.hsva(Theme.surface.hsvHue,
                           Theme.surface.hsvSaturation,
                           Theme.surface.hsvValue + 0.1,
                           0.5)
        }

        // ── Triángulo indicador ▼ (apunta al botón activo) ──
        // Se posiciona con el centro del botón activo (effX), no del popup
        // actual, así sigue apuntando al botón correcto aunque el popup
        // esté en medio de un slide.
        Canvas {
            width: 14; height: 10
            anchors.bottom: parent.bottom
            anchors.bottomMargin: -10
            x: confirmPopup.effX - confirmPopup.x - width / 2
            onPaint: {
                var ctx = getContext("2d")
                ctx.reset()
                ctx.beginPath()
                ctx.moveTo(0, 0)
                ctx.lineTo(width, 0)
                ctx.lineTo(width / 2, height)
                ctx.closePath()
                ctx.fillStyle = Qt.hsva(Theme.surface.hsvHue,
                                         Theme.surface.hsvSaturation,
                                         Theme.surface.hsvValue + 0.1,
                                         0.5)
                ctx.fill()
            }
            Component.onCompleted: requestPaint()
        }

        ColumnLayout {
            id: confirmPopupCol
            anchors.centerIn: parent
            spacing: 10

            Text {
                id: confirmPopupText
                Layout.alignment: Qt.AlignHCenter
                text: I18n.t("lockscreen.power.confirm_title")
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 12 }
            }

            // Botón "Confirmar" — estilo idéntico al "Aplicar" de
            // config/FontManager.qml, config/IconThemeManager.qml, etc.
            Rectangle {
                id: confirmPopupBtn
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: confirmPopupBtnText.implicitWidth + 32
                implicitHeight: 34
                radius: 8
                color: confirmPopupMA.pressed
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.65)
                    : confirmPopupHov.hovered
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                        : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                scale: confirmPopupMA.pressed ? 0.94 : 1.0
                Behavior on color {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 80 } }
                Behavior on scale {
                    enabled: !GamemodeService.gamemodeActive
                     NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                HoverHandler { id: confirmPopupHov }
                Text {
                    id: confirmPopupBtnText
                    anchors.centerIn: parent
                    text: I18n.t("lockscreen.power.confirm_button")
                    color: Theme.accent
                    font { pixelSize: 13; bold: true; family: Theme.fontFamily }
                }
                MouseArea {
                    id: confirmPopupMA
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (confirmPopup.targetBtn) {
                            confirmPopup.targetBtn.modelData.proc.running = true
                        }
                        powerButtons.setConfirming(-1)
                    }
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // CAPA DE DISMISS para confirmaciones de botones de energía
    // Cubre toda la pantalla mientras hay una confirmación activa.
    // z:5 → debajo de los powerButtons (z:8) cuando confirman, pero encima
    // del resto del contenido (wallpaper, reloj). Así clicks en espacio
    // vacío dismissan, pero los botones y el tooltip siguen respondiendo.
    // ─────────────────────────────────────────────────────────────────────────
    MouseArea {
        anchors.fill: parent
        z: 5
        enabled: powerButtons.confirmingIndex >= 0
        visible: enabled
        hoverEnabled: false
        onClicked: powerButtons.setConfirming(-1)
    }

    // ─────────────────────────────────────────────────────────────────────────
    // CAPA DE TRANSICIÓN DE ENTRADA — captura de pantalla pre-lock
    //
    // Se carga encima de todo con opacity:1 para que el primer frame del
    // lockscreen sea idéntico al escritorio.  Luego hace fade-out para revelar
    // el lockscreen con blur y reloj.
    //
    // Si screenshotPath está vacío (grim no disponible) la Image no carga nada
    // y el overlay tiene opacity:0 directamente.
    // ─────────────────────────────────────────────────────────────────────────
    // ─────────────────────────────────────────────────────────────────────────
    // CAPA DE CAPTURA — usada en ambas transiciones:
    //   ENTRADA (lock):   opacity 1 → 0  revela el lockscreen
    //   SALIDA (unlock):  opacity 0 → 1  vuelve al escritorio antes de liberar
    // ─────────────────────────────────────────────────────────────────────────
    Image {
        id: screenshotOverlay
        anchors.fill: parent
        source: root.context.screenshotPath
        fillMode: Image.PreserveAspectCrop
        smooth: true
        z: 100
        opacity: (source !== "" && !root.context.isSuspendLock) ? 1 : 0

        // ── ENTRADA: retardo mínimo → fade-out para revelar el lockscreen ──
        Timer {
            id: snapFadeTimer
            interval: 50
            repeat: false
            running: screenshotOverlay.source !== "" && !root.context.isSuspendLock
            onTriggered: snapFadeOut.start()
        }

        NumberAnimation {
            id: snapFadeOut
            target: screenshotOverlay
            property: "opacity"
            from: 1; to: 0
            duration: 250
            easing.type: Easing.InOutCubic
        }

        // ── SALIDA: fade-in de la captura → completa el unlock ──
        Connections {
            target: root.context
            function onUnlockReady() {
                // Si el source fue limpiado, recargarlo antes de animar
                if (screenshotOverlay.source === "")
                    screenshotOverlay.source = root.context.screenshotPath
                snapFadeIn.start()
            }
        }

        NumberAnimation {
            id: snapFadeIn
            target: screenshotOverlay
            property: "opacity"
            from: 0; to: 1
            duration: 450
            easing.type: Easing.OutCubic
            onStopped: root.context.completeUnlock()
        }
    }

}
