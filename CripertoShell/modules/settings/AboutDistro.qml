// AboutDistro.qml — vista "Acerca de → Distribución".
//
// Banner superior con carrusel infinito (desplazamiento horizontal hacia la
// derecha sobre degradado en diagonal), logo mitad dentro/fuera del banner
// sin efecto 3D, PRETTY_NAME dentro en blanco, enlace URL más grande fuera con
// degradado diagonal animado, botones por ANSI_COLOR (fallback top-1 SVG) y
// tarjeta de información del sistema.

import "."
import CripertoShell 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

Item {
    id: root

    // Modo de color para el banner:
    // 1) >= 2 colores extraídos del .svg del logo (evitando oscuros/puros)
    // 2) Variaciones generadas desde ANSI_COLOR
    // 3) Logo desenfocado y reescalado atrás (o Theme.accent si tampoco hay logo)
    readonly property var bannerColors: {
        if (DistroInfo.svgColors && DistroInfo.svgColors.length >= 2)
            return DistroInfo.svgColors;
        if (DistroInfo.ansiGradientColors && DistroInfo.ansiGradientColors.length >= 2)
            return DistroInfo.ansiGradientColors;
        return [];
    }
    readonly property bool useLogoFallback: bannerColors.length < 2 && DistroInfo.logoPath !== ""
    readonly property var effectiveGradientColors: {
        var raw = [];
        if (bannerColors.length >= 2) {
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
        var a = Theme.accent;
        var h = a.hsvHue >= 0 ? a.hsvHue : 0;
        return [
            Qt.hsva(h, Math.min(1, a.hsvSaturation * 1.05), Math.max(0.55, a.hsvValue * 0.80), 1).toString(),
            Qt.hsva(h, a.hsvSaturation, Math.max(0.65, a.hsvValue), 1).toString(),
            Qt.hsva((h + 0.05) % 1.0, Math.max(0.2, a.hsvSaturation * 0.85), Math.min(1, Math.max(0.75, a.hsvValue * 1.15 + 0.08)), 1).toString()
        ];
    }

    // Colores para botones y tarjeta de info: ANSI_COLOR primario, top-1 del SVG de fallback
    readonly property color baseBtnColor: {
        if (DistroInfo.ansiColor !== "")
            return Qt.color(DistroInfo.ansiColor);
        if (DistroInfo.svgTopColor !== "")
            return Qt.color(DistroInfo.svgTopColor);
        return Theme.accent;
    }
    readonly property real baseBtnHue: baseBtnColor.hsvHue >= 0 ? baseBtnColor.hsvHue : 0
    readonly property real baseBtnSat: baseBtnColor.hsvSaturation
    readonly property real baseBtnVal: baseBtnColor.hsvValue

    // Variación más clara y legible (inspirada en MediaColors/MediaColorSource)
    readonly property color readableBtnColor: Qt.hsva(
        baseBtnHue,
        baseBtnSat > 0.08 ? Math.max(0.25, baseBtnSat * 0.72) : baseBtnSat,
        Math.min(1.0, Math.max(0.84, baseBtnVal + 0.25)),
        1.0
    )

    // Colores aclarados para el texto URL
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

    readonly property var actionButtons: [
        { icon: "folder.svg",      label: I18n.t("config.distro.docs"),    url: DistroInfo.docsUrl    },
        { icon: "headphones.svg",  label: I18n.t("config.distro.support"), url: DistroInfo.supportUrl },
        { icon: "alert.svg",       label: I18n.t("config.distro.bug"),     url: DistroInfo.bugUrl     },
        { icon: "shield-lock.svg", label: I18n.t("config.distro.privacy"), url: DistroInfo.privacyUrl }
    ]

    readonly property var systemRows: [
        {
            label: I18n.t("config.distro.distro_type", "Tipo de distribución") + ":",
            value: DistroInfo.idLike !== "" ? DistroInfo.idLike : (DistroInfo.id !== "" ? DistroInfo.id : "—")
        },
        {
            label: I18n.t("config.distro.version", "Versión") + ":",
            value: DistroInfo.version !== "" ? DistroInfo.version : "—"
        },
        {
            label: I18n.t("config.distro.kernel", "Kernel") + ":",
            value: DistroInfo.kernelVersion !== "" ? DistroInfo.kernelVersion : "—"
        },
        {
            label: I18n.t("config.distro.packages", "Paquetes") + ":",
            value: DistroInfo.packageCount !== "" ? DistroInfo.packageCount : "—"
        }
    ]

    function _openUrl(u) {
        if (!u || u === "" || u.charAt(0) === "{")
            return;
        Qt.openUrlExternally(u);
    }

    // Stops para una baldosa periodica [c0 .. c_{n-1}, c0] (hasta 4 colores)
    function _tileStopPos(idx, cols) {
        var count = (cols && cols.length >= 2) ? Math.min(4, cols.length) : 2;
        if (idx >= count)
            return 1.0;
        return idx / count;
    }

    function _tileStopColor(idx, cols) {
        if (!cols || cols.length === 0)
            return Theme.accent;
        var count = Math.min(4, cols.length);
        if (count < 2 || idx >= count)
            return cols[0];
        return cols[idx];
    }

    // Stops para tira doble (carrusel del enlace URL)
    function _doubleStopPos(idx, cols) {
        var count = (cols && cols.length >= 2) ? Math.min(4, cols.length) : 2;
        if (idx >= count * 2)
            return 1.0;
        return idx / (count * 2.0);
    }

    function _doubleStopColor(idx, cols) {
        if (!cols || cols.length === 0)
            return Theme.accent;
        var count = Math.min(4, cols.length);
        if (count < 2 || idx >= count * 2)
            return cols[0];
        return cols[idx % count];
    }

    Component.onCompleted: DistroInfo.loadExtras()

    Flickable {
        id: scroll

        anchors.fill: parent
        contentHeight: col.implicitHeight + 16
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: CustomScrollBar { id: vbar }

        ColumnLayout {
            id: col

            x: 10
            width: scroll.width - 20 - vbar.reservedSpace
            spacing: 14

            // ── Header ───────────────────────────────────────────────────
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 4
                spacing: 4

                Text {
                    text: I18n.t("config.distro.title")
                    color: Theme.text

                    font {
                        pixelSize: 22
                        bold: true
                        family: Theme.fontFamilyDisplay
                    }
                }

                Text {
                    text: I18n.t("config.distro.subtitle")
                    color: Theme.muted

                    font {
                        pixelSize: 12
                        family: Theme.fontFamily
                    }
                }
            }

            // ── Hero Banner + Logo mitad dentro/fuera + URL fuera ────────
            Item {
                id: heroSection

                readonly property real bannerH: 132
                readonly property real logoSize: 100
                readonly property real overflowH: Math.max(logoSize / 2, DistroInfo.homeUrl !== "" ? (10 + urlContainer.implicitHeight + 4) : 0)

                Layout.fillWidth: true
                implicitHeight: bannerH + overflowH

                ClippingRectangle {
                    id: banner

                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                    }
                    height: heroSection.bannerH
                    radius: 14
                    color: Qt.hsva(Theme.surface.hsvHue < 0 ? 0 : Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 1)

                    // Modos 1 y 2: Degradado en diagonal (-30°) desplazándose horizontalmente hacia la derecha
                    Item {
                        id: bannerCarouselWrap

                        readonly property real tileW: Math.max(200, banner.width)
                        readonly property real angleDeg: -30
                        readonly property real cosA: Math.cos(Math.abs(angleDeg) * Math.PI / 180)
                        readonly property real period: tileW * cosA
                        readonly property real diagH: banner.height + tileW * 1.4

                        visible: !root.useLogoFallback
                        width: tileW * 2
                        height: banner.height
                        x: -tileW

                        NumberAnimation on x {
                            from: -bannerCarouselWrap.tileW
                            to: 0
                            duration: 10000
                            loops: Animation.Infinite
                            running: root.visible && !root.useLogoFallback && banner.width > 0 && Theme.animationsEnabled && !GamemodeService.gamemodeActive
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

                    // Modo 3 (Fallback): Logo propio ampliado y muy desenfocado atrás
                    Item {
                        anchors.fill: parent
                        visible: root.useLogoFallback

                        Image {
                            anchors.centerIn: parent
                            width: parent.width * 1.35
                            height: parent.height * 2.2
                            source: root.useLogoFallback ? DistroInfo.logoPath : ""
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

                    // Oscurecimiento del banner para mejorar visibilidad del logo y título
                    Rectangle {
                        anchors.fill: parent
                        color: Qt.rgba(0, 0, 0, 0.32)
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
                    width: heroSection.logoSize
                    height: heroSection.logoSize
                    z: 2

                    Rectangle {
                        anchors.fill: parent
                        radius: width / 2
                        visible: bannerLogo.status !== Image.Ready
                        color: Qt.hsva(Theme.accent.hsvHue < 0 ? 0 : Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                        border.color: Qt.rgba(1, 1, 1, 0.25)
                        border.width: 1

                        Image {
                            anchors.centerIn: parent
                            width: 42
                            height: 42
                            source: Theme.iconsPath + "lightbulb.svg"
                            sourceSize: Qt.size(42, 42)
                            layer.enabled: true

                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: "#FFFFFF"
                            }
                        }
                    }

                    Image {
                        id: bannerLogo

                        anchors.fill: parent
                        source: DistroInfo.logoPath
                        fillMode: Image.PreserveAspectFit
                        sourceSize: Qt.size(128, 128)
                        asynchronous: true
                        visible: status === Image.Ready
                        smooth: true
                        layer.enabled: visible

                        layer.effect: MultiEffect {
                            shadowEnabled: true
                            shadowColor: "#70000000"
                            shadowBlur: 0.4
                            shadowVerticalOffset: 4
                        }
                    }
                }

                // Título dentro del banner (blanco para legibilidad)
                Text {
                    id: distroTitle

                    x: logoSlot.x + logoSlot.width + 18
                    width: Math.max(40, heroSection.width - x - 20)
                    anchors.bottom: banner.bottom
                    anchors.bottomMargin: 12
                    z: 2
                    text: DistroInfo.prettyName !== ""
                        ? DistroInfo.prettyName
                        : (DistroInfo.name !== "" ? DistroInfo.name : I18n.t("config.distro.unknown"))
                    color: "#FFFFFF"
                    elide: Text.ElideRight

                    font {
                        pixelSize: 22
                        bold: true
                        family: Theme.fontFamilyDisplay
                    }
                }

                // Enlace URL fuera del banner (debajo), un poco más grande y con degradado diagonal animado
                Item {
                    id: urlContainer

                    readonly property real textW: Math.min(urlMaskText.implicitWidth, Math.max(40, heroSection.width - x - 20))

                    visible: DistroInfo.homeUrl !== ""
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
                            text: DistroInfo.homeUrl
                            color: "#FFFFFF"
                            elide: Text.ElideRight
                            renderType: Text.QtRendering

                            font {
                                pixelSize: Math.round(Theme.fontSizeBody * 1.15)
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

                        Item {
                            anchors.centerIn: parent
                            width: Math.max(200, urlContainer.textW * 1.6 + 80)
                            height: Math.max(80, urlContainer.height * 2 + 80)
                            rotation: -32

                            Rectangle {
                                id: urlCarouselStrip

                                readonly property real span: Math.max(160, parent.width)

                                width: span * 2
                                height: parent.height
                                x: -span

                                NumberAnimation on x {
                                    from: -urlCarouselStrip.span
                                    to: 0
                                    duration: 6500
                                    loops: Animation.Infinite
                                    running: root.visible && urlContainer.visible && Theme.animationsEnabled && !GamemodeService.gamemodeActive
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
                        onClicked: root._openUrl(DistroInfo.homeUrl)
                    }
                }
            }

            // ── Sección Inferior: Botones (Izq) + Tarjeta Sistema (Der) ──
            GridLayout {
                id: lowerGrid

                readonly property bool stacked: col.width < 460

                Layout.fillWidth: true
                columns: stacked ? 1 : 2
                columnSpacing: 14
                rowSpacing: 14

                // Columna izquierda: botones de acción verticales
                ColumnLayout {
                    id: actionsCol

                    Layout.fillWidth: true
                    Layout.preferredWidth: lowerGrid.stacked ? -1 : 1
                    Layout.alignment: Qt.AlignTop
                    spacing: 10

                    Repeater {
                        model: root.actionButtons

                        delegate: Rectangle {
                            id: actBtn

                            required property var modelData

                            visible: modelData.url !== ""
                            Layout.fillWidth: true
                            Layout.preferredHeight: 46
                            radius: 10
                            color: actMa.pressed
                                ? Qt.hsva(root.baseBtnHue, root.baseBtnSat, Math.min(1, root.baseBtnVal + 0.12), 0.45)
                                : actHov.hovered
                                    ? Qt.hsva(root.baseBtnHue, root.baseBtnSat, root.baseBtnVal, 0.34)
                                    : Qt.hsva(root.baseBtnHue, root.baseBtnSat, root.baseBtnVal, 0.22)
                            border.width: 1
                            border.color: actMa.pressed
                                ? Qt.hsva(root.baseBtnHue, root.baseBtnSat, root.baseBtnVal, 0.60)
                                : actHov.hovered
                                    ? Qt.hsva(root.baseBtnHue, root.baseBtnSat, root.baseBtnVal, 0.48)
                                    : Qt.hsva(root.baseBtnHue, root.baseBtnSat, root.baseBtnVal, 0.26)
                            scale: actMa.pressed ? 0.98 : 1.0

                            HoverHandler {
                                id: actHov
                            }

                            RowLayout {
                                anchors {
                                    fill: parent
                                    leftMargin: 14
                                    rightMargin: 14
                                }
                                spacing: 12

                                Image {
                                    width: 18
                                    height: 18
                                    source: Theme.iconsPath + actBtn.modelData.icon
                                    sourceSize: Qt.size(18, 18)
                                    layer.enabled: true

                                    layer.effect: MultiEffect {
                                        colorization: 1
                                        colorizationColor: root.readableBtnColor
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: actBtn.modelData.label
                                    color: root.readableBtnColor
                                    elide: Text.ElideRight

                                    font {
                                        pixelSize: Theme.fontSizeBody
                                        bold: true
                                        family: Theme.fontFamily
                                    }
                                }

                                Image {
                                    width: 14
                                    height: 14
                                    source: Theme.iconsPath + "chevron-right.svg"
                                    sourceSize: Qt.size(14, 14)
                                    layer.enabled: true

                                    layer.effect: MultiEffect {
                                        colorization: 1
                                        colorizationColor: root.readableBtnColor
                                    }
                                }
                            }

                            MouseArea {
                                id: actMa

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root._openUrl(actBtn.modelData.url)
                            }

                            Behavior on color {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                ColorAnimation { duration: 100 }
                            }

                            Behavior on border.color {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                ColorAnimation { duration: 100 }
                            }

                            Behavior on scale {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                NumberAnimation { duration: 100; easing.type: Easing.OutCubic }
                            }
                        }
                    }
                }

                // Columna derecha: Tarjeta de información del sistema
                Rectangle {
                    id: infoCard

                    Layout.fillWidth: true
                    Layout.preferredWidth: lowerGrid.stacked ? -1 : 1
                    Layout.alignment: Qt.AlignTop
                    implicitHeight: lowerGrid.stacked
                        ? (infoCol.implicitHeight + 32)
                        : Math.max(infoCol.implicitHeight + 32, actionsCol.implicitHeight)
                    radius: 12
                    color: Qt.hsva(root.baseBtnHue, root.baseBtnSat, root.baseBtnVal, 0.18)
                    border.width: 1
                    border.color: Qt.hsva(root.baseBtnHue, root.baseBtnSat, root.baseBtnVal, 0.26)

                    ColumnLayout {
                        id: infoCol

                        anchors {
                            left: parent.left
                            right: parent.right
                            top: parent.top
                            margins: 16
                        }
                        spacing: 14

                        Repeater {
                            model: root.systemRows

                            delegate: RowLayout {
                                required property var modelData

                                Layout.fillWidth: true
                                spacing: 10

                                Text {
                                    text: modelData.label
                                    color: Qt.hsva(Theme.text.hsvHue < 0 ? 0 : Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.65)
                                    elide: Text.ElideRight

                                    font {
                                        pixelSize: Theme.fontSizeBody
                                        family: Theme.fontFamily
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignRight
                                    text: modelData.value
                                    color: root.readableBtnColor
                                    elide: Text.ElideRight

                                    font {
                                        pixelSize: Theme.fontSizeBody
                                        bold: true
                                        family: Theme.fontFamilyMonospace
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
