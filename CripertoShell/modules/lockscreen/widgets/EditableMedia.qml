import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.Mpris
import CripertoShell 1.0
import ".."

WidgetWrapper {
    id: root

    property var mediaData: null
    objectData: mediaData

    baseContentWidth: effectiveData ? (effectiveData.baseWidth ?? 380) : 380
    baseContentHeight: effectiveData ? (effectiveData.baseHeight ?? 130) : 130

    // Dimensiones efectivas
    readonly property real baseW: driverWidth.value
    readonly property real baseH: driverHeight.value
    readonly property real effScaleX: Math.max(0.1, objScaleX * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real effScaleY: Math.max(0.1, objScaleY * objUniformScale * effectiveParallaxScale * effectiveMonitorScale)
    readonly property real minScale: Math.min(effScaleX, effScaleY)

    contentWidth: Math.max(40, (root.isPositionAnimating || root.isSizeAnimating) ? (baseW * effScaleX) : Math.round(baseW * effScaleX))
    contentHeight: Math.max(30, (root.isPositionAnimating || root.isSizeAnimating) ? (baseH * effScaleY) : Math.round(baseH * effScaleY))
    unscaledContentWidth: baseW
    unscaledContentHeight: baseH

    // Estado MPRIS (Mock en EditMode si no hay reproductor activo)
    readonly property bool isPlaying: hasPlayer ? (player.playbackState === MprisPlaybackState.Playing) : false

    readonly property string trackTitle: hasPlayer ? (player.trackTitle || I18n.t("lockscreen.media_no_playback", "No Playback")) : (root.isEditMode ? "Never Gonna Give You Up" : I18n.t("lockscreen.media_no_playback", "No Playback"))
    readonly property string trackArtist: hasPlayer ? (player.trackArtist || "") : (root.isEditMode ? "Rick Astley" : "")
    readonly property string coverUrl: hasPlayer ? (player.trackArtUrl || "") : ""
    readonly property real trackPosition: playerOverride === undefined ? LockEnv.mediaPosition : (hasPlayer ? (player.position || 0) : 45)
    readonly property real trackLength: playerOverride === undefined ? (LockEnv.mediaLength > 0 ? LockEnv.mediaLength : 213) : ((hasPlayer && player.length > 0) ? player.length : 213)
    readonly property real progressFraction: playerOverride === undefined
        ? LockEnv.mediaProgress
        : (trackLength > 0 ? Math.max(0, Math.min(1, trackPosition / trackLength)) : 0.0)

    // Colores de la tarjeta
    readonly property color cardBgColor: {
        if (!effectiveData) return Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.85)
        if (effectiveData.isCustomColor) return Qt.hsva(effectiveData.customHue ?? 0, effectiveData.customSat ?? 0, effectiveData.customVal ?? 1, effectiveData.fillAlpha ?? 0.85)
        return ColorUtils.resolveColorWithAlpha(effectiveData.textColorChoice ?? "surface", effectiveData.fillAlpha ?? 0.85)
    }

    readonly property color borderCol: {
        if (!effectiveData) return Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        if (effectiveData.strokeEnabled) {
            if (effectiveData.isCustomStrokeColor) return Qt.hsva(effectiveData.customStrokeHue ?? 0, effectiveData.customStrokeSat ?? 0, effectiveData.customStrokeVal ?? 0, 1.0)
            return ColorUtils.resolveColor(effectiveData.strokeColorChoice ?? "accent")
        }
        return Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
    }

    readonly property real borderW: (effectiveData && effectiveData.strokeEnabled) ? Math.max(0.5, (effectiveData.strokeWidth ?? 1.5) * root.minScale) : Math.max(0.5, 1.0 * root.minScale)
    readonly property var effectiveFillGradient: effectiveData ? (effectiveData.gradient || null) : null
    readonly property bool hasFillGradient: Boolean(!root.objLiquidGlassEnabled && root.effectiveFillGradient && root.effectiveFillGradient.enabled)
    readonly property var effectiveStrokeGradient: effectiveData ? (effectiveData.strokeGradient || null) : null
    readonly property bool hasStrokeGradient: Boolean(effectiveData && effectiveData.strokeEnabled && root.effectiveStrokeGradient && root.effectiveStrokeGradient.enabled)
    readonly property var effectiveGlassTintGradient: (root.objLiquidGlassEnabled && root.effectiveFillGradient && root.effectiveFillGradient.enabled) ? root.effectiveFillGradient : null

    // Tarjeta Visual Multimedia
    Item {
        x: (root.isPositionAnimating || root.isSizeAnimating) ? (root.objPosX - root.contentWidth / 2) : Math.round(root.objPosX - root.contentWidth / 2)
        y: (root.isPositionAnimating || root.isSizeAnimating) ? (root.objPosY - root.contentHeight / 2) : Math.round(root.objPosY - root.contentHeight / 2)
        width: root.contentWidth
        height: root.contentHeight
        rotation: root.objRotation
        opacity: root.objOpacity
        transformOrigin: Item.Center

        transform: PerspectiveTransform {
            originX: root.contentWidth * root.objPivotX
            originY: root.contentHeight * root.objPivotY
            perspX: root.objPerspX
            perspY: root.objPerspY
            focalDistance: root.objPerspDist
        }

        Loader {
            anchors.fill: parent
            active: root.objLiquidGlassEnabled && !LockEnv.gamemodeActive && (root.sharedWallpaperGlassSource !== null || root.wallpaperItem !== null)
            sourceComponent: LockLiquidGlass {
                anchors.fill: parent
                shapeMode: 0.0
                radiusTopLeft: Math.min(Math.min(width, height) * 0.5, Math.round(18 * root.effScaleY))
                radiusTopRight: radiusTopLeft
                radiusBottomRight: radiusTopLeft
                radiusBottomLeft: radiusTopLeft
                sharedSource: root.sharedWallpaperGlassSource
                wallpaperItem: root.wallpaperItem
                centerPos: Qt.point(root.objPosX, root.objPosY)
                screenSize: Qt.size(root.screenWidth, root.screenHeight)
                rotation: root.objRotation

                bezel: Math.max(1.0, root.objLiquidBezel * root.minScale)
                thickness: root.objLiquidThickness * root.minScale
                ior: root.objLiquidIor
                dispersion: root.objLiquidDispersion
                frost: root.objLiquidFrost
                saturation: root.objLiquidSaturation
                rim: root.objLiquidRim
                lightAngle: root.objLiquidLightAngle
                tintColor: root.cardBgColor
                tintGradient: root.effectiveGlassTintGradient
                tintAmount: root.objLiquidTintAmount
            }
        }

        Rectangle {
            id: mediaCard
            anchors.fill: parent
            radius: Math.min(Math.min(width, height) * 0.5, Math.round(18 * root.effScaleY))
            color: (root.objLiquidGlassEnabled || root.hasFillGradient) ? "transparent" : root.cardBgColor
            border.color: root.hasStrokeGradient ? "transparent" : root.borderCol
            border.width: root.hasStrokeGradient ? 0 : root.borderW

            Rectangle {
                anchors.fill: parent
                radius: mediaCard.radius
                visible: root.hasFillGradient
                color: "#ffffff"
                layer.enabled: root.hasFillGradient && root.visible
                layer.smooth: true
                layer.effect: (root.hasFillGradient && root.visible) ? fillGradEffectComp : null
            }

            Rectangle {
                anchors.fill: parent
                radius: mediaCard.radius
                visible: root.hasStrokeGradient
                color: "transparent"
                border.color: "#ffffff"
                border.width: root.borderW
                layer.enabled: root.hasStrokeGradient && root.visible
                layer.smooth: true
                layer.effect: (root.hasStrokeGradient && root.visible) ? strokeGradEffectComp : null
            }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Math.round(12 * Math.min(root.effScaleX, root.effScaleY))
                spacing: Math.round(8 * root.effScaleY)

                // Fila Superior: Portada + Info Canción + Botones
                RowLayout {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    spacing: Math.round(12 * root.effScaleX)

                    // Carátula del Álbum
                    ClippingRectangle {
                        Layout.preferredWidth: Math.round(68 * root.effScaleY)
                        Layout.preferredHeight: Math.round(68 * root.effScaleY)
                        Layout.alignment: Qt.AlignVCenter
                        radius: 12
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)

                        Image {
                            id: cardCoverImg
                            anchors.fill: parent
                            source: root.coverUrl !== "" ? root.coverUrl : ""
                            sourceSize: Qt.size(256, 256)
                            mipmap: true
                            smooth: true
                            asynchronous: true
                            cache: false
                            fillMode: Image.PreserveAspectCrop
                            visible: root.coverUrl !== "" && status === Image.Ready
                        }

                        // Placeholder si no hay carátula
                        Text {
                            visible: !cardCoverImg.visible
                            anchors.centerIn: parent
                            text: "🎵"
                            font {
                                family: Theme.fontFamily
                                pixelSize: Math.max(6, Math.round(28 * root.effScaleY))
                            }
                        }
                    }

                    // Metadatos del Tema
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: 2

                        Text {
                            text: root.trackTitle
                            color: Theme.text
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            font {
                                family: Theme.fontFamily
                                pixelSize: Math.max(5, Math.round(14 * root.effScaleY))
                                bold: true
                            }
                        }

                        Text {
                            visible: root.trackArtist !== ""
                            text: root.trackArtist
                            color: Theme.muted
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                            font {
                                family: Theme.fontFamily
                                pixelSize: Math.max(4, Math.round(11 * root.effScaleY))
                            }
                        }
                    }

                    // Controles de Reproducción
                    RowLayout {
                        Layout.alignment: Qt.AlignVCenter
                        spacing: Math.round(6 * root.effScaleX)

                        // Anterior
                        Rectangle {
                            width: Math.round(30 * root.effScaleY)
                            height: Math.round(30 * root.effScaleY)
                            radius: width / 2
                            color: prevHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : "transparent"
                            HoverHandler { id: prevHover }
                            Text {
                                anchors.centerIn: parent
                                text: "⏮"
                                color: Theme.text
                                font {
                                    family: Theme.fontFamily
                                    pixelSize: Math.max(5, Math.round(13 * root.effScaleY))
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (root.player && root.player.canGoPrevious !== false && typeof root.player.previous === "function") root.player.previous()
                            }
                        }

                        // Play / Pause
                        Rectangle {
                            width: Math.round(36 * root.effScaleY)
                            height: Math.round(36 * root.effScaleY)
                            radius: width / 2
                            color: Theme.accent
                            scale: playHover.hovered ? 1.08 : 1.0
                            Behavior on scale {
                                enabled: LockEnv.animationsAllowed
                                NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                            }
                            HoverHandler { id: playHover }
                            Text {
                                anchors.centerIn: parent
                                text: root.isPlaying ? "⏸" : "▶"
                                color: Theme.background
                                font {
                                    family: Theme.fontFamily
                                    pixelSize: Math.max(5, Math.round(15 * root.effScaleY))
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (root.player && root.player.canTogglePlaying !== false && typeof root.player.togglePlaying === "function") root.player.togglePlaying()
                            }
                        }

                        // Siguiente
                        Rectangle {
                            width: Math.round(30 * root.effScaleY)
                            height: Math.round(30 * root.effScaleY)
                            radius: width / 2
                            color: nextHover.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : "transparent"
                            HoverHandler { id: nextHover }
                            Text {
                                anchors.centerIn: parent
                                text: "⏭"
                                color: Theme.text
                                font {
                                    family: Theme.fontFamily
                                    pixelSize: Math.max(5, Math.round(13 * root.effScaleY))
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (root.player && root.player.canGoNext !== false && typeof root.player.next === "function") root.player.next()
                            }
                        }
                    }
                }

                // Barra de Progreso
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.max(3, Math.round(4 * root.effScaleY))
                    radius: height / 2
                    color: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.20)

                    Rectangle {
                        anchors.left: parent.left
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        radius: parent.radius
                        width: parent.width * root.progressFraction
                        color: Theme.accent

                        Behavior on width {
                            enabled: LockEnv.animationsAllowed
                            NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                        }
                    }
                }
            }
        }
    }

    Component {
        id: fillGradEffectComp
        LockGradientEffect {
            gradientData: root.effectiveFillGradient
        }
    }

    Component {
        id: strokeGradEffectComp
        LockGradientEffect {
            gradientData: root.effectiveStrokeGradient
        }
    }
}
