import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import CripertoShell 1.0

Item {
    id: cardRoot

    required property string modelData
    required property int index

    readonly property bool isCurrent: WallpaperConfig.globalIndex === index
    readonly property bool isRecent: index < WallpaperConfig.recentCount
    readonly property bool isApplied: (WallpaperConfig.activeMonitorWallpaper !== "" && modelData === WallpaperConfig.activeMonitorWallpaper)
    readonly property bool isVideo: WallpaperConfig.isVideoFile(modelData)
    readonly property string extBadge: WallpaperConfig.getFileExtension(modelData)
    readonly property color highlightColor: isApplied ? Theme.color3 : Theme.accent
    readonly property bool isApplying: WallpaperConfig.isApplying && isCurrent
    readonly property bool isCarouselMoving: (typeof ListView !== "undefined" && ListView.view && ListView.view.isMoving) ? true : false

    readonly property string fileName: {
        var s = modelData || ""
        var idx = s.lastIndexOf("/")
        return idx >= 0 ? s.substring(idx + 1) : s
    }

    readonly property real cardWidth: 218
    readonly property real baseHeight: 134
    readonly property real chinHeight: WallpaperConfig.originalAspectMode ? 0 : 29

    width: cardWidth
    height: isCurrent ? (baseHeight + chinHeight) : baseHeight

    Behavior on height {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        SpringAnimation {
            spring:  10.00
            damping: 0.65
            mass:    1.00
            epsilon: 2.00
        }
    }

    // Contenedor principal con marco estilizado
    Rectangle {
        id: cardFrame
        anchors.fill: parent
        radius: (typeof HyprlandConfig !== "undefined" && HyprlandConfig.rounding >= 0) ? HyprlandConfig.rounding : 14
        clip: true

        color: isCurrent
            ? highlightColor
            : cardHov.hovered
              ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
              : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.04), 0.85)

        border.color: isCurrent
            ? highlightColor
            : isApplied
              ? Theme.color3
              : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14)
        border.width: (isCurrent || isApplied) ? 2 : 1.5

        Behavior on color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 150 }
        }
        Behavior on border.color {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            ColorAnimation { duration: 150 }
        }

        HoverHandler {
            id: cardHov
        }

        // Thumbnail Superior
        ClippingRectangle {
            id: thumbClip
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                topMargin: 6
                leftMargin: 6
                rightMargin: 6
            }
            height: cardRoot.baseHeight - 12
            radius: Math.max(0, cardFrame.radius - 4)
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue * 0.7, 0.9)
            clip: true

            Image {
                id: thumbImg
                anchors.fill: parent
                source: cardRoot.modelData !== "" ? WallpaperConfig.getPosterUrl(cardRoot.modelData) : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true
                cache: false
                mipmap: false
                sourceSize: Qt.size(206, 122)

                onStatusChanged: {
                    if (status === Image.Error && cardRoot.isVideo) {
                        WallpaperConfig.ensureVideoPoster(cardRoot.modelData)
                    }
                }
            }

            Connections {
                target: WallpaperConfig
                function onPosterCacheVersionChanged() {
                    if (cardRoot.isVideo && thumbImg.status === Image.Error && cardRoot.modelData !== "") {
                        var u = WallpaperConfig.getPosterUrl(cardRoot.modelData)
                        if (u !== "") {
                            thumbImg.source = ""
                            thumbImg.source = u
                        }
                    }
                }
            }

            // Overlay de tinte cuando está seleccionado
            Rectangle {
                anchors.fill: parent
                radius: thumbClip.radius
                color: isCurrent ? Qt.hsva(highlightColor.hsvHue, highlightColor.hsvSaturation, highlightColor.hsvValue, 0.12) : "transparent"
                Behavior on color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: 130 }
                }
            }

            // Indicador de fondo actualmente aplicado (esquina superior izquierda)
            Rectangle {
                visible: cardRoot.isApplied
                anchors {
                    top: parent.top
                    left: parent.left
                    margins: 7
                }
                width: appliedRow.implicitWidth + 10
                height: 20
                radius: 6
                color: Qt.rgba(0, 0, 0, 0.65)
                border.color: Qt.hsva(Theme.color3.hsvHue, Theme.color3.hsvSaturation, Theme.color3.hsvValue, 0.50)
                border.width: 1

                RowLayout {
                    id: appliedRow
                    anchors.centerIn: parent
                    spacing: 4

                    Image {
                        width: 11; height: 11
                        source: Theme.iconsPath + "check-box.svg"
                        sourceSize: Qt.size(11, 11)
                        layer.enabled: visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.color3
                        }
                    }

                    Text {
                        text: I18n.t("config.wallpaper.applied_badge", "Current")
                        color: Theme.color3
                        font {
                            pixelSize: 9
                            family: Theme.fontFamily
                            bold: true
                        }
                    }
                }
            }

            // Indicador de reciente (esquina superior izquierda, si no es el actual)
            Rectangle {
                visible: !cardRoot.isApplied && cardRoot.isRecent
                anchors {
                    top: parent.top
                    left: parent.left
                    margins: 7
                }
                width: recentRow.implicitWidth + 10
                height: 20
                radius: 6
                color: Qt.rgba(0, 0, 0, 0.65)
                border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                border.width: 1

                RowLayout {
                    id: recentRow
                    anchors.centerIn: parent
                    spacing: 4

                    Image {
                        width: 11; height: 11
                        source: Theme.iconsPath + "recent.svg"
                        sourceSize: Qt.size(11, 11)
                        layer.enabled: visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.accent
                        }
                    }

                    Text {
                        text: I18n.t("config.wallpaper.recent_badge", "Recent")
                        color: Theme.accent
                        font {
                            pixelSize: 9
                            family: Theme.fontFamily
                            bold: true
                        }
                    }
                }
            }

            // Indicador de video (esquina superior derecha)
            Rectangle {
                visible: cardRoot.isVideo
                anchors {
                    top: parent.top
                    right: parent.right
                    margins: 7
                }
                width: videoBadgeRow.implicitWidth + 12
                height: 20
                radius: 6
                color: Qt.rgba(0, 0, 0, 0.72)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.25)
                border.width: 1

                FontMetrics {
                    id: videoBadgeFm
                    font: videoBadgeText.font
                }

                Row {
                    id: videoBadgeRow
                    anchors.centerIn: parent
                    spacing: 2

                    Image {
                        width: 12; height: 12
                        anchors.verticalCenter: parent.verticalCenter
                        source: Theme.iconsPath + "play.svg"
                        sourceSize: Qt.size(12, 12)
                    }

                    Text {
                        id: videoBadgeText
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.verticalCenterOffset: Math.round((videoBadgeFm.descent + videoBadgeFm.capHeight - videoBadgeFm.ascent) / 2)
                        text: cardRoot.extBadge !== "" ? cardRoot.extBadge : "VIDEO"
                        color: "#ffffff"
                        verticalAlignment: Text.AlignVCenter
                        font {
                            pixelSize: 10
                            family: Theme.fontFamily
                            bold: true
                        }
                    }
                }
            }

            // Placeholder / Cargando / Error
            Item {
                anchors.fill: parent
                visible: thumbImg.status !== Image.Ready

                Image {
                    id: statusIcon
                    anchors.centerIn: parent
                    width: 22; height: 22
                    sourceSize: Qt.size(22, 22)
                    opacity: 0.6
                    transformOrigin: Item.Center
                    source: thumbImg.status === Image.Loading
                        ? Theme.iconsPath + "loading.svg"
                        : thumbImg.status === Image.Error
                          ? Theme.iconsPath + "error.svg"
                          : Theme.iconsPath + "image.svg"
                    layer.enabled: visible
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.muted
                    }

                    SequentialAnimation {
                        id: hourglassAnim
                        running: thumbImg.status === Image.Loading && !cardRoot.isCarouselMoving && (cardRoot.Window.window ? cardRoot.Window.window.visible : false) && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        loops: Animation.Infinite

                        NumberAnimation {
                            target: statusIcon
                            property: "rotation"
                            from: 0
                            to: 180
                            duration: 550
                            easing.type: Easing.InOutCubic
                        }
                        PauseAnimation {
                            duration: 700
                        }
                        NumberAnimation {
                            target: statusIcon
                            property: "rotation"
                            from: 180
                            to: 360
                            duration: 550
                            easing.type: Easing.InOutCubic
                        }
                        PauseAnimation {
                            duration: 700
                        }

                        onStopped: {
                            if (statusIcon.rotation !== 0) {
                                statusIcon.rotation = 0
                            }
                        }
                    }
                }
            }
        }

        // Chin Inferior Extendido con SpringAnimation
        Item {
            id: chinItem
            anchors {
                top: thumbClip.bottom
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            visible: opacity > 0.01
            opacity: (cardRoot.isCurrent && !WallpaperConfig.originalAspectMode) ? 1.0 : 0.0

            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
            }

            RowLayout {
                anchors {
                    fill: parent
                    leftMargin: 10
                    rightMargin: 10
                }
                spacing: 6

                // Indicador de aplicando
                Rectangle {
                    visible: cardRoot.isApplying
                    width: 14; height: 14
                    color: "transparent"

                    Image {
                        anchors.fill: parent
                        source: Theme.iconsPath + "refresh.svg"
                        sourceSize: Qt.size(14, 14)
                        layer.enabled: visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: cardRoot.isCurrent ? Theme.textOn(cardRoot.highlightColor) : Theme.text
                        }
                    }

                    NumberAnimation on rotation {
                        from: 0; to: 360; duration: 900
                        loops: Animation.Infinite
                        running: cardRoot.isApplying && (cardRoot.Window.window ? cardRoot.Window.window.visible : false) && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        easing.type: Easing.Linear
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: cardRoot.isApplying ? I18n.t("wallpaper.applying", "Aplicando...") : cardRoot.fileName
                    color: cardRoot.isCurrent ? Theme.textOn(cardRoot.highlightColor) : Theme.text
                    font {
                        pixelSize: 11
                        family: Theme.fontFamily
                        bold: true
                    }
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }

        // MouseArea interactiva
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (cardRoot.isCurrent) {
                    WallpaperConfig.setOriginalAspectMode(false)
                    WallpaperConfig.applyCurrent()
                } else {
                    WallpaperConfig.selectIndex(cardRoot.index)
                }
            }
            onDoubleClicked: {
                WallpaperConfig.setOriginalAspectMode(false)
                WallpaperConfig.selectIndex(cardRoot.index)
                WallpaperConfig.applyCurrent()
            }
        }
    }
}
