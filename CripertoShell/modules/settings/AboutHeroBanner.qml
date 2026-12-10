// AboutHeroBanner.qml — banner superior reutilizable para "Acerca de" (Distro / Dotfiles).
//
// Carrusel infinito de degradado en diagonal (-30°) con desplazamiento horizontal
// hacia la derecha (se pausa automáticamente durante redimensionamiento de ventana),
// fallback a logo desenfocado, logo mitad dentro/fuera sin 3D, título blanco con
// sombra y URL exterior más grande con degradado diagonal animado.

import "."
import CripertoShell 1.0
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets

Item {
    id: root

    property string title: ""
    property string url: ""
    property string logoSource: ""
    property string bannerImageSource: ""
    property string fallbackIcon: "lightbulb.svg"
    property var bannerColors: []
    property bool useLogoFallback: false
    property color fallbackColor: Theme.accent
    property bool logoClickable: false
    property bool _resizing: false

    signal logoClicked(var mouse)

    readonly property real bannerH: 132
    readonly property real logoSize: 100
    readonly property real overflowH: Math.max(logoSize / 2, url !== "" ? (10 + urlContainer.implicitHeight + 4) : 0)

    readonly property var effectiveGradientColors: {
        var raw = [];
        if (bannerColors && bannerColors.length >= 2) {
            for (var i = 0; i < bannerColors.length; i++)
                raw.push(bannerColors[i]);
            raw.sort(function(a, b) {
                var ca = Qt.color(a);
                var cb = Qt.color(b);
                var ha = ca.hsvHue >= 0 ? ca.hsvHue : 0;
                var hb = cb.hsvHue >= 0 ? cb.hsvHue : 0;
                if (Math.abs(ha - hb) > 0.04)
                    return ha - hb;
                return ca.hsvValue - cb.hsvValue;
            });
            return raw;
        }
        var fb = fallbackColor;
        var h = fb.hsvHue >= 0 ? fb.hsvHue : 0;
        var s = fb.hsvSaturation;
        var v = fb.hsvValue;
        return [
            Qt.hsva(h, Math.min(1, s * 1.05), Math.max(0.55, v * 0.80), 1).toString(),
            Qt.hsva(h, s, Math.max(0.65, v), 1).toString(),
            Qt.hsva((h + 0.05) % 1.0, Math.max(0.2, s * 0.85), Math.min(1, Math.max(0.75, v * 1.15 + 0.08)), 1).toString()
        ];
    }

    readonly property var urlGradientColors: {
        var src = effectiveGradientColors;
        var out = [];
        for (var i = 0; i < src.length; i++) {
            var c = Qt.color(src[i]);
            var h = c.hsvHue >= 0 ? c.hsvHue : 0;
            var s = c.hsvSaturation;
            var v = c.hsvValue;
            out.push(Qt.hsva(h, s > 0.08 ? Math.max(0.25, s * 0.75) : s, Math.min(1.0, Math.max(0.82, v + 0.25)), 1.0).toString());
        }
        return out;
    }

    function _openUrl(u) {
        if (!u || u === "" || u.charAt(0) === "{")
            return;
        Qt.openUrlExternally(u);
    }

    function _tileStopPos(idx, cols) {
        var count = (cols && cols.length >= 2) ? Math.min(4, cols.length) : 2;
        if (idx >= count)
            return 1.0;
        return idx / count;
    }

    function _tileStopColor(idx, cols) {
        if (!cols || cols.length === 0)
            return root.fallbackColor;
        var count = Math.min(4, cols.length);
        if (count < 2 || idx >= count)
            return cols[0];
        return cols[idx];
    }

    function _doubleStopPos(idx, cols) {
        var count = (cols && cols.length >= 2) ? Math.min(4, cols.length) : 2;
        if (idx >= count * 2)
            return 1.0;
        return idx / (count * 2.0);
    }

    function _doubleStopColor(idx, cols) {
        if (!cols || cols.length === 0)
            return root.fallbackColor;
        var count = Math.min(4, cols.length);
        if (count < 2 || idx >= count * 2)
            return cols[0];
        return cols[idx % count];
    }

    implicitHeight: bannerH + overflowH

    onWidthChanged: {
        if (width > 0) {
            _resizing = true;
            resizeSettleTimer.restart();
        }
    }

    Timer {
        id: resizeSettleTimer

        interval: 180
        repeat: false
        onTriggered: {
            root._resizing = false;
            if (bannerAnim.running)
                bannerAnim.restart();
            if (urlAnim.running)
                urlAnim.restart();
        }
    }

    ClippingRectangle {
        id: banner

        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
        }
        height: root.bannerH
        radius: 14
        color: Qt.hsva(Theme.surface.hsvHue < 0 ? 0 : Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 1)

        // Modos 1 y 2: Degradado diagonal (-30°) desplazándose horizontalmente hacia la derecha
        Item {
            id: bannerCarouselWrap

            readonly property real tileW: Math.max(200, banner.width)
            readonly property real angleDeg: -30
            readonly property real cosA: Math.cos(Math.abs(angleDeg) * Math.PI / 180)
            readonly property real period: tileW * cosA
            readonly property real diagH: banner.height + tileW * 1.4

            visible: root.bannerImageSource === "" && !root.useLogoFallback
            width: tileW * 2
            height: banner.height
            x: -tileW

            NumberAnimation on x {
                id: bannerAnim

                from: -bannerCarouselWrap.tileW
                to: 0
                duration: 10000
                loops: Animation.Infinite
                running: root.visible && root.bannerImageSource === "" && !root.useLogoFallback && banner.width > 0 && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                paused: running && root._resizing
            }

            Item {
                anchors.centerIn: parent
                width: bannerCarouselWrap.period * 5
                height: bannerCarouselWrap.diagH
                rotation: bannerCarouselWrap.angleDeg

                Row {
                    anchors.fill: parent
                    spacing: 0

                    Repeater {
                        model: 5

                        delegate: Rectangle {
                            width: bannerCarouselWrap.period
                            height: bannerCarouselWrap.diagH

                            gradient: Gradient {
                                orientation: Gradient.Horizontal

                                GradientStop { position: root._tileStopPos(0, root.effectiveGradientColors); color: root._tileStopColor(0, root.effectiveGradientColors) }
                                GradientStop { position: root._tileStopPos(1, root.effectiveGradientColors); color: root._tileStopColor(1, root.effectiveGradientColors) }
                                GradientStop { position: root._tileStopPos(2, root.effectiveGradientColors); color: root._tileStopColor(2, root.effectiveGradientColors) }
                                GradientStop { position: root._tileStopPos(3, root.effectiveGradientColors); color: root._tileStopColor(3, root.effectiveGradientColors) }
                                GradientStop { position: root._tileStopPos(4, root.effectiveGradientColors); color: root._tileStopColor(4, root.effectiveGradientColors) }
                            }
                        }
                    }
                }
            }
        }

        // Imagen SVG/PNG estática de banner personalizada (ej. CripertoShellBanner.svg en Dotfiles)
        Image {
            anchors.fill: parent
            visible: root.bannerImageSource !== ""
            source: root.bannerImageSource
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(1280, 720)
            asynchronous: true
            smooth: true
            mipmap: true
        }

        // Modo 3 (Fallback): Logo propio ampliado y muy desenfocado atrás
        Item {
            anchors.fill: parent
            visible: root.bannerImageSource === "" && root.useLogoFallback

            Image {
                anchors.centerIn: parent
                width: parent.width * 1.35
                height: parent.height * 2.2
                source: root.useLogoFallback ? root.logoSource : ""
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(256, 256)
                asynchronous: true
                smooth: true
                layer.enabled: root.useLogoFallback && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive

                layer.effect: MultiEffect {
                    blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                    blur: 1.0
                    blurMax: HyprlandConfig.quickshellBlurMax
                }
            }
        }

        // Borde sutil del banner
        Rectangle {
            anchors.fill: parent
            radius: banner.radius
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(1, 1, 1, 0.12)
        }
    }

    // Logo mitad dentro y mitad fuera del borde inferior del banner (sin 3D)
    Item {
        id: logoSlot

        x: 24
        y: banner.height - height / 2
        width: root.logoSize
        height: root.logoSize
        z: 2

        // Contenedor con margen extra para que la sombra en las 4 direcciones no se recorte
        Item {
            anchors.centerIn: parent
            width: logoSlot.width + 32
            height: logoSlot.height + 32
            layer.enabled: !GamemodeService.gamemodeActive

            Rectangle {
                anchors.centerIn: parent
                width: logoSlot.width
                height: logoSlot.height
                radius: width / 2
                visible: bannerLogo.status !== Image.Ready
                color: Qt.hsva(Theme.surface.hsvHue < 0 ? 0 : Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.04), 1.0)

                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: Qt.hsva(root.fallbackColor.hsvHue < 0 ? 0 : root.fallbackColor.hsvHue, root.fallbackColor.hsvSaturation, root.fallbackColor.hsvValue, 0.25)
                    border.color: Qt.rgba(1, 1, 1, 0.25)
                    border.width: 1
                }

                Item {
                    anchors.centerIn: parent
                    width: 58
                    height: 58
                    layer.enabled: bannerLogo.status !== Image.Ready && !GamemodeService.gamemodeActive

                    Image {
                        anchors.centerIn: parent
                        width: 42
                        height: 42
                        source: Theme.iconsPath + root.fallbackIcon
                        sourceSize: Qt.size(42, 42)
                        layer.enabled: true

                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: "#FFFFFF"
                        }
                    }

                    layer.effect: MultiEffect {
                        shadowEnabled: !GamemodeService.gamemodeActive
                        shadowColor: "#99000000"
                        shadowBlur: 0.5
                        shadowHorizontalOffset: 0
                        shadowVerticalOffset: 0
                    }
                }
            }

            Image {
                id: bannerLogo

                anchors.centerIn: parent
                width: logoSlot.width
                height: logoSlot.height
                source: root.logoSource
                fillMode: Image.PreserveAspectFit
                sourceSize: Qt.size(128, 128)
                asynchronous: true
                visible: status === Image.Ready
                smooth: true
            }

            layer.effect: MultiEffect {
                shadowEnabled: !GamemodeService.gamemodeActive
                shadowColor: "#B8000000"
                shadowBlur: 0.7
                shadowHorizontalOffset: 0
                shadowVerticalOffset: 0
                shadowScale: 1.02
            }
        }

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: root.logoClickable ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: (mouse) => root.logoClicked(mouse)
        }
    }

    // Título dentro del banner en blanco con sombra
    Text {
        id: distroTitle

        x: logoSlot.x + logoSlot.width + 18
        width: Math.max(40, root.width - x - 20)
        anchors.bottom: banner.bottom
        anchors.bottomMargin: 12
        z: 2
        text: root.title
        color: "#FFFFFF"
        elide: Text.ElideRight
        layer.enabled: !GamemodeService.gamemodeActive

        font {
            pixelSize: 22
            bold: true
            family: Theme.fontFamilyDisplay
        }

        layer.effect: MultiEffect {
            shadowEnabled: !GamemodeService.gamemodeActive
            shadowColor: "#99000000"
            shadowBlur: 0.45
            shadowVerticalOffset: 2
        }
    }

    // Enlace URL fuera del banner (debajo), tamaño medio/semi-bold y degradado diagonal animado
    Item {
        id: urlContainer

        readonly property real textW: Math.min(urlMaskText.implicitWidth, Math.max(40, root.width - x - 20))

        visible: root.url !== ""
        x: logoSlot.x + logoSlot.width + 18
        width: textW
        height: urlMaskText.implicitHeight
        implicitHeight: urlMaskText.implicitHeight
        anchors.top: banner.bottom
        anchors.topMargin: 10
        z: 2

        Item {
            id: urlMask

            width: urlContainer.textW
            height: urlContainer.height
            visible: false
            layer.enabled: true

            Text {
                id: urlMaskText

                width: urlContainer.textW
                text: root.url
                color: "#FFFFFF"
                elide: Text.ElideRight
                renderType: Text.QtRendering

                font {
                    pixelSize: Math.round(Theme.fontSizeBody * 1.18)
                    weight: Font.DemiBold
                    family: Theme.fontFamily
                    underline: urlHov.hovered
                }
            }
        }

        Item {
            id: urlGradSrc

            width: urlContainer.textW
            height: urlContainer.height
            visible: false
            clip: true
            layer.enabled: true

            Rectangle {
                anchors.fill: parent
                visible: root.bannerImageSource !== ""
                color: root.fallbackColor
            }

            Item {
                anchors.centerIn: parent
                width: Math.max(200, urlContainer.textW * 1.6 + 80)
                height: Math.max(80, urlContainer.height * 2 + 80)
                rotation: -32
                visible: root.bannerImageSource === ""

                Rectangle {
                    id: urlCarouselStrip

                    readonly property real span: Math.max(160, parent.width)

                    width: span * 2
                    height: parent.height
                    x: -span

                    NumberAnimation on x {
                        id: urlAnim

                        from: -urlCarouselStrip.span
                        to: 0
                        duration: 6500
                        loops: Animation.Infinite
                        running: root.visible && urlContainer.visible && root.bannerImageSource === "" && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        paused: running && root._resizing
                    }

                    gradient: Gradient {
                        orientation: Gradient.Horizontal

                        GradientStop { position: root._doubleStopPos(0, root.urlGradientColors); color: root._doubleStopColor(0, root.urlGradientColors) }
                        GradientStop { position: root._doubleStopPos(1, root.urlGradientColors); color: root._doubleStopColor(1, root.urlGradientColors) }
                        GradientStop { position: root._doubleStopPos(2, root.urlGradientColors); color: root._doubleStopColor(2, root.urlGradientColors) }
                        GradientStop { position: root._doubleStopPos(3, root.urlGradientColors); color: root._doubleStopColor(3, root.urlGradientColors) }
                        GradientStop { position: root._doubleStopPos(4, root.urlGradientColors); color: root._doubleStopColor(4, root.urlGradientColors) }
                        GradientStop { position: root._doubleStopPos(5, root.urlGradientColors); color: root._doubleStopColor(5, root.urlGradientColors) }
                        GradientStop { position: root._doubleStopPos(6, root.urlGradientColors); color: root._doubleStopColor(6, root.urlGradientColors) }
                        GradientStop { position: root._doubleStopPos(7, root.urlGradientColors); color: root._doubleStopColor(7, root.urlGradientColors) }
                        GradientStop { position: root._doubleStopPos(8, root.urlGradientColors); color: root._doubleStopColor(8, root.urlGradientColors) }
                    }
                }
            }
        }

        MultiEffect {
            anchors.fill: parent
            source: urlGradSrc
            maskEnabled: true
            maskSource: urlMask
            brightness: urlHov.hovered ? 0.16 : 0.0

            Behavior on brightness {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 100 }
            }
        }

        HoverHandler {
            id: urlHov
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root._openUrl(root.url)
        }
    }
}
