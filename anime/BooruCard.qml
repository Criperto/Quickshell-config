// BooruCard.qml — Tarjeta individual: thumbnail + overlay con 3 acciones.
//
// Acciones (cada botón con tooltip + frosted backdrop blur):
//   1. Abrir original en navegador (file_url).
//   2. Ir a la página de la fuente (post.source, con rewrite de pixiv viejo).
//   3. Descargar el archivo original a Pictures/anime/{SFW|NSFW}.

import "."
import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell.Widgets

Item {
    id: root
    required property var post

    // ── Helpers ───────────────────────────────────────────────────────────────
    function _getDomain(url) {
        if (!url) return ""
        const m = url.match(/^https?:\/\/(?:www\.)?([^\/?#]+)/i)
        return m ? m[1] : ""
    }

    function _rewriteSource(url) {
        if (!url) return ""
        // Pixiv legacy → canonical artworks URL.
        let m = url.match(/pixiv\.net\/.*[?&]illust_id=(\d+)/i)
        if (m) return "https://www.pixiv.net/en/artworks/" + m[1]
        m = url.match(/pixiv\.net\/(?:member_illust|i)\/(\d+)/i)
        if (m) return "https://www.pixiv.net/en/artworks/" + m[1]
        return url
    }

    readonly property string sourceUrl:   _rewriteSource(post.source)
    readonly property string sourceLabel: _getDomain(sourceUrl)
    readonly property bool   hasSource:   sourceUrl !== ""

    readonly property real ratio: (post.width > 0 && post.height > 0)
        ? Math.max(0.55, Math.min(1.6, post.width / post.height))
        : 0.85

    implicitWidth: 200
    implicitHeight: width / ratio

    // ── Componente reutilizable: botón con backdrop blur + tooltip ────────────
    component FrostedAction: Item {
        id: fb
        property string tooltip: ""
        property string iconSource: ""
        property bool enabledBtn: true
        property Item backdrop                 // ítem cuyos píxeles se blurean por detrás
        signal triggered()

        implicitWidth: 38
        implicitHeight: 38
        opacity: enabledBtn ? 1 : 0.35

        // Backdrop blur (sólo activo en hover del overlay padre, ahorra GPU).
        ShaderEffectSource {
            id: bgSrc
            anchors.fill: parent
            sourceItem: fb.backdrop
            sourceRect: {
                if (!fb.backdrop) return Qt.rect(0, 0, 0, 0)
                const p = fb.mapToItem(fb.backdrop, 0, 0)
                return Qt.rect(p.x, p.y, fb.width, fb.height)
            }
            live: hoverArea.hovered
            hideSource: false
            layer.enabled: true
            layer.smooth: true
            layer.effect: MultiEffect {
                blurEnabled: true
                blur: 1.0
                blurMax: 32
                saturation: 0.2
            }
        }

        // Tint translúcido + borde sutil sobre el blur.
        Rectangle {
            anchors.fill: parent
            radius: 10
            color: btnMa.pressed
                ? "#88000000"
                : btnHov.hovered ? "#55000000" : "#33000000"
            border.color: btnHov.hovered ? "#55FFFFFF" : "#33FFFFFF"
            border.width: 1
            Behavior on color        { ColorAnimation { duration: 100 } }
            Behavior on border.color { ColorAnimation { duration: 100 } }
        }

        // Clip al radius para el blur quede contenido.
        Rectangle {
            anchors.fill: parent
            radius: 10
            color: "transparent"
            border.color: "transparent"
            // truco: aplicar el clip vía layer del padre
        }

        Image {
            id: ico
            anchors.centerIn: parent
            source: fb.iconSource
            sourceSize.width: 18; sourceSize.height: 18
            width: 18; height: 18
            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: "#FFFFFF"
            }
            scale: btnMa.pressed ? 0.85 : 1
            Behavior on scale { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
        }

        HoverHandler { id: btnHov }
        MouseArea {
            id: btnMa
            anchors.fill: parent
            cursorShape: fb.enabledBtn ? Qt.PointingHandCursor : Qt.ArrowCursor
            enabled: fb.enabledBtn
            onClicked: fb.triggered()
        }

        // ── Tooltip ───────────────────────────────────────────────────────────
        Item {
            id: tipWrap
            z: 200
            anchors.bottom: parent.top
            anchors.bottomMargin: 8
            anchors.horizontalCenter: parent.horizontalCenter
            width: tip.width
            height: tip.height + 6
            opacity: btnHov.hovered && fb.tooltip !== "" ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

            // Backdrop blur del tooltip (live sólo cuando visible).
            ShaderEffectSource {
                id: tipBg
                anchors.fill: tip
                sourceItem: fb.backdrop
                sourceRect: {
                    if (!fb.backdrop) return Qt.rect(0, 0, 0, 0)
                    const p = tip.mapToItem(fb.backdrop, 0, 0)
                    return Qt.rect(p.x, p.y, tip.width, tip.height)
                }
                live: tipWrap.visible
                hideSource: false
                layer.enabled: true
                layer.smooth: true
                layer.effect: MultiEffect {
                    blurEnabled: true
                    blur: 1.0
                    blurMax: 32
                    saturation: 0.2
                }
            }

            Rectangle {
                id: tip
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.top
                radius: 6
                implicitWidth:  tipText.implicitWidth + 14
                implicitHeight: tipText.implicitHeight + 8
                color: "#90000000"
                border.color: "#55FFFFFF"
                border.width: 1

                Text {
                    id: tipText
                    anchors.centerIn: parent
                    text: fb.tooltip
                    color: "#FFFFFF"
                    elide: Text.ElideRight
                    font {
                        pixelSize: 11
                        bold: true
                        family: Theme.fontFamily
                    }
                }
            }
        }
    }

    // ── Card visual ───────────────────────────────────────────────────────────
    ClippingRectangle {
        id: cardClip
        anchors.fill: parent
        radius: 12
        color: Qt.hsva(Theme.surface.hsvHue,
                       Math.min(1, Theme.surface.hsvSaturation),
                       Math.min(1, Theme.surface.hsvValue + 0.04), 1)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        border.width: 1

        Image {
            id: thumb
            anchors.fill: parent
            source: root.post.preview_url
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: true
            sourceSize.width: Math.max(160, Math.round(root.width * 1.6))
        }

        // Spinner
        Image {
            visible: thumb.status === Image.Loading
            anchors.centerIn: parent
            sourceSize.width: 20; sourceSize.height: 20
            width: 20; height: 20
            source: Theme.iconsPath + "loading.svg"
            opacity: 0.55
            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: Theme.muted
            }
            RotationAnimator on rotation {
                from: 0; to: 360
                duration: 900
                loops: Animation.Infinite
                running: thumb.status === Image.Loading
            }
        }

        Rectangle {
            visible: thumb.status === Image.Error
            anchors.fill: parent
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.85)
            Text {
                anchors.centerIn: parent
                text: "⚠"
                color: Theme.warning
                font { pixelSize: 22; family: Theme.fontFamily }
            }
        }

        // Etiqueta NSFW
        Rectangle {
            visible: root.post.is_nsfw
            anchors {
                left: parent.left; top: parent.top
                margins: 6
            }
            implicitWidth: nsfwLbl.implicitWidth + 12
            implicitHeight: 18
            radius: 9
            color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.85)
            Text {
                id: nsfwLbl
                anchors.centerIn: parent
                text: I18n.t("anime.card.nsfw_badge", "NSFW")
                color: Theme.textOn(parent.color)
                font {
                    pixelSize: 9
                    bold: true
                    family: Theme.fontFamily
                    letterSpacing: 0.8
                    capitalization: Font.AllUppercase
                }
            }
        }

        // ── Overlay con acciones ──────────────────────────────────────────────
        Item {
            id: overlay
            anchors.fill: parent
            opacity: hoverArea.hovered ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 150 } }

            // Tinte oscuro suave para mejorar contraste de los botones flotantes.
            Rectangle {
                anchors.fill: parent
                color: "#40000000"
            }

            RowLayout {
                anchors.centerIn: parent
                spacing: 8

                FrostedAction {
                    backdrop: thumb
                    tooltip:  I18n.t("anime.card.open_original", "Abrir original")
                    iconSource: Theme.iconsPath + "external-link.svg"
                    onTriggered: if (root.post.file_url) Qt.openUrlExternally(root.post.file_url)
                }

                FrostedAction {
                    backdrop: thumb
                    tooltip:  root.hasSource ? root.sourceLabel : I18n.t("anime.card.no_source", "Sin fuente")
                    enabledBtn: root.hasSource
                    iconSource: Theme.iconsPath + "link.svg"
                    onTriggered: if (root.hasSource) Qt.openUrlExternally(root.sourceUrl)
                }

                FrostedAction {
                    backdrop: thumb
                    tooltip:  I18n.t("anime.card.download", "Descargar")
                    iconSource: Theme.iconsPath + "download.svg"
                    onTriggered: BooruService.downloadImage(root.post)
                }

                FrostedAction {
                    backdrop: thumb
                    tooltip:  I18n.t("anime.card.set_wallpaper", "Establecer como fondo")
                    iconSource: Theme.iconsPath + "wallpaper.svg"
                    onTriggered: BooruService.downloadAndSetWallpaper(root.post)
                }
            }
        }

        HoverHandler { id: hoverArea }
    }
}
