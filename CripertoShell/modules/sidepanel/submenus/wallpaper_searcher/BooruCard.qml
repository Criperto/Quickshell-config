// BooruCard.qml — Tarjeta individual: thumbnail + overlay con 4 acciones y físicas elásticas.
//
// Rediseñado con:
//   • Hover de la tarjeta con Spring Physics (escala de 1.05 con Easing.OutBack).
//   • Botones de acción Frosted con rebote de escala interactiva (Easing.OutBack).
//   • Tooltips alineados al sistema de temas de Quickshell con sombras fluidas.

import CripertoShell 1.0
import Quickshell
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell.Widgets
import Quickshell.Io

Item {
    id: root
    required property var post

    property bool isResizing: false

    property real _stableSourceWidth: 0

    onIsResizingChanged: {
        if (!isResizing) {
            _stableSourceWidth = Math.max(160, Math.round(root.width * 1.6))
        }
    }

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

    readonly property int actionBtnSize: Math.min(38, Math.max(26, Math.floor((root.width - 28) / 4)))
    readonly property int actionSpacing: Math.min(8, Math.max(4, Math.floor((root.width - 4 * actionBtnSize - 16) / 3)))

    implicitWidth: 200
    implicitHeight: width / ratio
    z: hoverArea.hovered ? 10 : 0

    // Animación de Spring Scale en la tarjeta al hacer hover
    scale: hoverArea.hovered ? 1.04 : 1.0
    Behavior on scale {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 250; easing.type: Easing.OutBack }
    }

    // ── Caching y descarga local de previsualizaciones ─────────────────────────
    property string imageSource: ""

    readonly property string cachedPreviewPath: {
        if (!root.post || !root.post.preview_url) return ""
        let fname = root.post.preview_url.split("/").pop().split("?")[0]
        if (root.post.id) fname = root.post.id + "_" + fname
        return BooruService.cacheDir + "/" + fname
    }

    onPostChanged: {
        imageSource = ""
        if (root.post && root.post.preview_url !== "") {
            cacheLoader.running = false
            cacheLoader.running = true
        }
    }

    Component.onCompleted: {
        _stableSourceWidth = Math.max(160, Math.round(root.width * 1.6))
        if (root.post && root.post.preview_url !== "") {
            cacheLoader.running = true
        }
    }

    Component.onDestruction: {
        cacheLoader.running = false
    }

    Process {
        id: cacheLoader
        running: false
        command: [
            "/bin/sh", "-c",
            "L=\"$1\"; U=\"$2\"; mkdir -p \"$(dirname \"$L\")\" && if [ -f \"$L\" ] && [ -s \"$L\" ]; then touch -c \"$L\"; else (curl --fail -L -sS -A \"quickshell-wallpaper-searcher\" \"$U\" -o \"$L\" || (rm -f \"$L\"; exit 1)); fi",
            "_",
            cachedPreviewPath,
            root.post ? (root.post.preview_url || "") : ""
        ]
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                root.imageSource = "file://" + cachedPreviewPath
                BooruService.requestCachePrune()
            } else {
                root.imageSource = (root.post ? (root.post.preview_url || "") : "")
            }
        }
    }

    // ── Componente reutilizable: botón con backdrop blur + tooltip ────────────
    component FrostedAction: Item {
        id: fb
        property string tooltip: ""
        property string iconSource: ""
        property bool enabledBtn: true
        property Item backdrop                 // ítem cuyos píxeles se blurean por detrás
        signal triggered()

        implicitWidth: root.actionBtnSize
        implicitHeight: root.actionBtnSize
        opacity: enabledBtn ? 1 : 0.35

        // Rebote de escala interactiva en el botón
        scale: btnMa.pressed ? 0.88 : (btnHov.hovered ? 1.12 : 1.0)
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 220; easing.type: Easing.OutBack }
        }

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
            live: hoverArea.hovered && Theme.animationsEnabled && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
            visible: Theme.animationsEnabled && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
            hideSource: false
            layer.enabled: visible
            layer.smooth: true
            layer.effect: MultiEffect {
                blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                blur: 1.0
                blurMax: HyprlandConfig.quickshellBlurMax
                saturation: 0.2
            }
        }

        // Tint translúcido + borde sutil sobre el blur.
        Rectangle {
            anchors.fill: parent
            radius: 10
            color: btnMa.pressed
                ? "#88000000"
                : btnHov.hovered ? "#66000000" : "#38000000"
            border.color: btnHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.6) : "#33FFFFFF"
            border.width: 1
            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 100 }
            }
            Behavior on border.color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 100 }
            }
        }

        Image {
            id: ico
            anchors.centerIn: parent
            source: fb.iconSource
            sourceSize.width: Math.round(root.actionBtnSize * 0.48)
            sourceSize.height: Math.round(root.actionBtnSize * 0.48)
            width: Math.round(root.actionBtnSize * 0.48)
            height: Math.round(root.actionBtnSize * 0.48)
            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: "#FFFFFF"
            }
        }

        HoverHandler {
            id: btnHov
            onHoveredChanged: {
                if (hovered && fb.tooltip !== "") {
                    cardTooltip.text = fb.tooltip
                    cardTooltip.targetItem = fb
                    cardTooltip.active = true
                } else if (!hovered && cardTooltip.targetItem === fb) {
                    cardTooltip.active = false
                }
            }
        }
        MouseArea {
            id: btnMa
            anchors.fill: parent
            cursorShape: fb.enabledBtn ? Qt.PointingHandCursor : Qt.ArrowCursor
            enabled: fb.enabledBtn
            onClicked: fb.triggered()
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
        border.color: hoverArea.hovered
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        border.width: 1
        Behavior on border.color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 150 }
        }

        Image {
            id: thumb
            anchors.fill: parent
            source: root.imageSource
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            sourceSize.width: root.isResizing ? root._stableSourceWidth : Math.max(160, Math.round(root.width * 1.6))
        }

        // Spinner
        Image {
            id: cardSpinner
            visible: thumb.status === Image.Loading || root.imageSource === ""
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
            NumberAnimation {
                target: cardSpinner
                property: "rotation"
                from: 0; to: 360
                duration: 900
                loops: Animation.Infinite
                running: cardSpinner.visible && !GamemodeService.gamemodeActive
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

        // Badges Row (NSFW y VIDEO)
        Row {
            anchors {
                left: parent.left; top: parent.top
                margins: 6
            }
            spacing: 6

            // Etiqueta NSFW
            Rectangle {
                visible: root.post.is_nsfw
                implicitWidth: nsfwLbl.implicitWidth + 12
                implicitHeight: 18
                radius: 9
                color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.85)
                Text {
                    id: nsfwLbl
                    anchors.centerIn: parent
                    text: I18n.t("wallpaper_searcher.card.nsfw_badge", "NSFW")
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

            // Etiqueta VIDEO
            Rectangle {
                visible: !!root.post.is_video
                implicitWidth: videoLbl.implicitWidth + 12
                implicitHeight: 18
                radius: 9
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.85)
                Text {
                    id: videoLbl
                    anchors.centerIn: parent
                    text: I18n.t("wallpaper_searcher.card.video_badge", "VIDEO")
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
        }

        // ── Overlay con acciones ──────────────────────────────────────────────
        Item {
            id: overlay
            anchors.fill: parent
            opacity: hoverArea.hovered ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 180 }
            }

            // Tinte oscuro suave para mejorar contraste de los botones flotantes.
            Rectangle {
                anchors.fill: parent
                color: "#40000000"
            }

            RowLayout {
                anchors.centerIn: parent
                spacing: root.actionSpacing

                FrostedAction {
                    backdrop: thumb
                    tooltip:  I18n.t("wallpaper_searcher.card.open_original", "Abrir original")
                    iconSource: Theme.iconsPath + "external-link.svg"
                    onTriggered: if (root.post.file_url) Qt.openUrlExternally(root.post.file_url)
                }

                FrostedAction {
                    backdrop: thumb
                    tooltip:  root.hasSource ? root.sourceLabel : I18n.t("wallpaper_searcher.card.no_source", "Sin fuente")
                    enabledBtn: root.hasSource
                    iconSource: Theme.iconsPath + "link.svg"
                    onTriggered: if (root.hasSource) Qt.openUrlExternally(root.sourceUrl)
                }

                FrostedAction {
                    backdrop: thumb
                    tooltip:  I18n.t("wallpaper_searcher.card.download", "Descargar")
                    iconSource: Theme.iconsPath + "download.svg"
                    onTriggered: BooruService.downloadImage(root.post)
                }

                FrostedAction {
                    backdrop: thumb
                    tooltip:  root.post.is_video
                        ? I18n.t("wallpaper_searcher.card.set_wallpaper_video_disabled", "Solo disponible para imágenes")
                        : I18n.t("wallpaper_searcher.card.set_wallpaper", "Establecer como fondo")
                    enabledBtn: !root.post.is_video
                    iconSource: Theme.iconsPath + "wallpaper.svg"
                    onTriggered: BooruService.downloadAndSetWallpaper(root.post)
                }
            }
        }

        HoverHandler { id: hoverArea }
    }

    // ── Tooltip a nivel de tarjeta (fuera de cardClip para evitar clipping) ────
    Item {
        id: cardTooltip
        z: 9999
        property string text: ""
        property Item targetItem: null
        property bool active: false

        opacity: active && text !== "" ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
        }

        width: tipRec.width
        height: tipRec.height + 6

        // Posicionado 8px arriba del botón que lo dispara
        y: {
            if (!targetItem) return 0
            const p = root.mapFromItem(targetItem, 0, 0)
            return Math.max(4, p.y - height - 8)
        }

        // Centrado horizontalmente con respecto al botón que lo dispara (acotado a la tarjeta)
        x: {
            if (!targetItem) return 0
            const p = root.mapFromItem(targetItem, targetItem.width / 2, 0)
            return Math.max(4, Math.min(root.width - width - 4, p.x - width / 2))
        }

        Rectangle {
            id: tipRec
            radius: 8
            implicitWidth: tipText.implicitWidth + 14
            implicitHeight: tipText.implicitHeight + 8
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.max(0.1, Theme.surface.hsvValue - 0.25), 0.96)
            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)
            border.width: 1

            layer.enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#50000000"
                shadowBlur: 0.4
                shadowVerticalOffset: 4
            }

            Text {
                id: tipText
                anchors.centerIn: parent
                text: cardTooltip.text
                color: Theme.text
                font {
                    pixelSize: 10
                    bold: true
                    family: Theme.fontFamily
                }
            }
        }
    }
}
