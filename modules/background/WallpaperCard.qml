import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import quickshell 1.0

Item {
    id: cardRoot

    required property string modelData
    required property int index

    readonly property bool isCurrent: WallpaperConfig.globalIndex === index
    readonly property bool isRecent: index < WallpaperConfig.recentCount
    readonly property bool isApplying: WallpaperConfig.isApplying && isCurrent

    readonly property string fileName: {
        var s = modelData || ""
        var idx = s.lastIndexOf("/")
        return idx >= 0 ? s.substring(idx + 1) : s
    }

    readonly property real cardWidth: 218
    readonly property real baseHeight: 134
    readonly property real chinHeight: 36

    width: cardWidth
    height: isCurrent ? (baseHeight + chinHeight) : baseHeight

    Behavior on height {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        SpringAnimation {
            spring: 3.8
            damping: 0.28
        }
    }

    // Contenedor principal con marco estilizado
    Rectangle {
        id: cardFrame
        anchors.fill: parent
        radius: 20
        clip: true

        color: isCurrent
            ? Qt.hsva(Theme.accent.hsvHue, Math.min(1, Theme.accent.hsvSaturation * 0.7), Theme.accent.hsvValue, 0.18)
            : cardHov.hovered
              ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
              : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.04), 0.75)

        border.color: isCurrent
            ? Theme.accent
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.14)
        border.width: isCurrent ? 2 : 1.5

        Behavior on color {
            enabled: Theme.animationsEnabled
            ColorAnimation { duration: 150 }
        }
        Behavior on border.color {
            enabled: Theme.animationsEnabled
            ColorAnimation { duration: 150 }
        }

        HoverHandler {
            id: cardHov
        }

        // ── Thumbnail Superior ──────────────────────────────────────────────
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
            radius: 15
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue * 0.7, 0.9)
            clip: true

            Image {
                id: thumbImg
                anchors.fill: parent
                source: cardRoot.modelData !== "" ? "file://" + cardRoot.modelData : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                smooth: true
                cache: false
                mipmap: false
                sourceSize: Qt.size(206, 122)
            }

            // Overlay de tinte cuando está seleccionado
            Rectangle {
                anchors.fill: parent
                radius: 15
                color: isCurrent ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.10) : "transparent"
                Behavior on color {
                    enabled: Theme.animationsEnabled
                    ColorAnimation { duration: 130 }
                }
            }

            // Indicador de reciente (esquina superior izquierda)
            Rectangle {
                visible: cardRoot.isRecent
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
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.accent
                        }
                    }

                    Text {
                        text: I18n.t("config.wallpaper.recent_badge", "Reciente")
                        color: Theme.accent
                        font {
                            pixelSize: 9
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
                    anchors.centerIn: parent
                    width: 22; height: 22
                    sourceSize: Qt.size(22, 22)
                    opacity: 0.6
                    source: thumbImg.status === Image.Loading
                        ? Theme.iconsPath + "loading.svg"
                        : thumbImg.status === Image.Error
                          ? Theme.iconsPath + "error.svg"
                          : Theme.iconsPath + "image.svg"
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.muted
                    }
                }
            }
        }

        // ── Chin Inferior Extendido con SpringAnimation ─────────────────────
        Item {
            id: chinItem
            anchors {
                top: thumbClip.bottom
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            visible: opacity > 0.01
            opacity: cardRoot.isCurrent ? 1.0 : 0.0

            Behavior on opacity {
                enabled: Theme.animationsEnabled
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
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.accent
                        }
                    }

                    NumberAnimation on rotation {
                        from: 0; to: 360; duration: 900
                        loops: Animation.Infinite
                        running: cardRoot.isApplying
                        easing.type: Easing.Linear
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: cardRoot.isApplying ? I18n.t("wallpaper.applying", "Aplicando...") : cardRoot.fileName
                    color: cardRoot.isCurrent ? Theme.accent : Theme.text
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
                    WallpaperConfig.applyCurrent()
                } else {
                    WallpaperConfig.selectIndex(cardRoot.index)
                }
            }
            onDoubleClicked: {
                WallpaperConfig.selectIndex(cardRoot.index)
                WallpaperConfig.applyCurrent()
            }
        }
    }
}
