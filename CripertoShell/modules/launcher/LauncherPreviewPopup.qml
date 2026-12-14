import CripertoShell 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell.Widgets

Rectangle {
    id: root

    parent: root.shell ? root.shell.overlayParent : null

    property var shell: null
    property bool active: false
    property bool ready: true
    property string mode: "image" // "image" | "text" | "richtext" | "color"
    property string imageSource: ""
    property string textContent: ""
    property string title: ""
    property string subtitle: ""
    property color swatchColor: "transparent"
    property string position: "right" // "left" | "right" | "top" | "bottom"
    property int previewWidth: 320
    property int previewHeight: 180
    property real bgOpacity: AppService.effectiveBgOpacity
    property real bodyOpacity: 1.0
    property real cornerRadius: 14

    readonly property bool hasContent: (mode === "image" && imageSource !== "")
        || ((mode === "text" || mode === "richtext") && textContent !== "")
        || (mode === "color" && !Qt.colorEqual(swatchColor, "transparent"))

    readonly property bool _shouldShow: Boolean(
        shell && shell.windowVisible && active && ready && hasContent
        && (mode !== "image" || previewImg.status !== Image.Error)
    )
    readonly property bool _animEnabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

    readonly property int _clampedW: Math.min(Math.max(120, previewWidth), Math.max(120, (shell ? shell.windowWidth : 1920) - 16))
    readonly property int _clampedH: Math.min(Math.max(80, previewHeight), Math.max(80, (shell ? shell.windowHeight : 1080) - 16))
    readonly property string _resolvedPosition: {
        if (!shell) return position
        var gap = 16
        var winW = shell.windowWidth
        var winH = shell.windowHeight
        if (position === "left") {
            var leftSpace = shell.pillX - gap - 8
            var rightSpace = winW - (shell.pillX + shell.pillWidth + gap) - 8
            if (leftSpace < _clampedW && rightSpace > leftSpace) return "right"
            return "left"
        }
        if (position === "top") {
            var topSpace = shell.pillY - gap - 8
            var bottomSpace = winH - (shell.pillY + shell.cardHeight + gap) - 8
            if (topSpace < _clampedH && bottomSpace > topSpace) return "bottom"
            return "top"
        }
        if (position === "bottom") {
            var botSpace = winH - (shell.pillY + shell.cardHeight + gap) - 8
            var upSpace = shell.pillY - gap - 8
            if (botSpace < _clampedH && upSpace > botSpace) return "top"
            return "bottom"
        }
        var rSpace = winW - (shell.pillX + shell.pillWidth + gap) - 8
        var lSpace = shell.pillX - gap - 8
        if (rSpace < _clampedW && lSpace > rSpace) return "left"
        return "right"
    }

    width: _clampedW
    height: _clampedH
    radius: cornerRadius
    clip: true

    x: {
        if (!shell) return 0
        var winW = shell.windowWidth
        var rawX
        switch (_resolvedPosition) {
            case "left":
                rawX = shell.pillX - _clampedW - 16
                break
            case "top":
            case "bottom":
                rawX = shell.pillX + (shell.pillWidth - _clampedW) / 2
                break
            default:
                rawX = shell.pillX + shell.pillWidth + 16
                break
        }
        return Math.max(8, Math.min(Math.max(8, winW - _clampedW - 8), rawX))
    }

    y: {
        if (!shell) return 0
        var winH = shell.windowHeight
        var rawY
        switch (_resolvedPosition) {
            case "top":
                rawY = shell.pillY - _clampedH - 16
                break
            case "bottom":
                rawY = shell.pillY + shell.cardHeight + 16
                break
            default:
                rawY = shell.pillY + shell.cardHeight / 2 - _clampedH / 2
                break
        }
        return Math.max(8, Math.min(Math.max(8, winH - _clampedH - 8), rawY))
    }

    Behavior on x {
        enabled: root.visible && root._animEnabled
        SpringAnimation {
            spring: 10.0
            damping: 0.65
            mass: 1.00
            epsilon: 0.50
        }
    }

    Behavior on y {
        enabled: root.visible && root._animEnabled
        SpringAnimation {
            spring: 10.0
            damping: 0.65
            mass: 1.00
            epsilon: 0.50
        }
    }

    Behavior on width {
        enabled: root._animEnabled
        SpringAnimation {
            spring: 10.0
            damping: 0.65
            mass: 1.00
            epsilon: 0.50
        }
    }

    Behavior on height {
        enabled: root._animEnabled
        SpringAnimation {
            spring: 10.0
            damping: 0.65
            mass: 1.00
            epsilon: 0.50
        }
    }

    visible: Boolean(shell && shell.windowVisible && opacity > 0.001)
    opacity: _shouldShow ? bodyOpacity : 0.0

    Behavior on opacity {
        enabled: root._animEnabled
        NumberAnimation {
            duration: 220
            easing.type: Easing.OutCubic
        }
    }

    color: Theme.elevatedSurface(Theme.surface, 0.07, -0.07, Math.min(1.0, root.bgOpacity + 0.15))
    border.color: Qt.hsva(Theme.text.hsvHue < 0 ? 0.0 : Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
    border.width: 1

    layer.enabled: visible && !GamemodeService.gamemodeActive
    layer.effect: MultiEffect {
        shadowEnabled: !GamemodeService.gamemodeActive
        shadowColor: "#C0000000"
        shadowBlur: 0.75
        shadowVerticalOffset: 10
        shadowHorizontalOffset: 0
    }

    // Image preview
    Item {
        id: imageContainer
        visible: root.mode === "image"
        anchors.fill: parent
        anchors.margins: 10
        clip: true

        readonly property real imgAspect: (previewImg.implicitWidth > 0 && previewImg.implicitHeight > 0)
            ? (previewImg.implicitWidth / previewImg.implicitHeight)
            : (width / Math.max(1, height))
        readonly property real boxAspect: width / Math.max(1, height)
        readonly property int fittedWidth: (width <= 0 || height <= 0) ? 0
            : Math.max(1, boxAspect > imgAspect ? Math.round(height * imgAspect) : width)
        readonly property int fittedHeight: (width <= 0 || height <= 0) ? 0
            : Math.max(1, boxAspect > imgAspect ? height : Math.round(width / Math.max(0.01, imgAspect)))

        ClippingRectangle {
            id: previewImageClip
            anchors.centerIn: parent
            width: imageContainer.fittedWidth
            height: imageContainer.fittedHeight
            radius: root.cornerRadius > 0
                ? Math.min(Math.max(4, root.cornerRadius - 4), Math.floor(Math.min(width, height) / 4))
                : 0
            color: "transparent"
            clip: true

            Image {
                id: previewImg
                anchors.fill: parent
                source: ((root.visible || root._shouldShow) && root.mode === "image" && root.imageSource !== "") ? root.imageSource : ""
                fillMode: Image.PreserveAspectCrop
                smooth: true
                mipmap: true
                asynchronous: true
                cache: false
                sourceSize: Qt.size(Math.max(64, Math.round(root._clampedW - 20)), Math.max(64, Math.round(root._clampedH - 20)))
            }
        }
    }

    // Text / RichText preview
    Item {
        id: textContainer
        visible: root.mode === "text" || root.mode === "richtext"
        anchors.fill: parent
        anchors.margins: 12
        clip: true

        Column {
            id: textHeader
            visible: root.title !== "" || root.subtitle !== ""
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
            }
            spacing: 2

            Text {
                visible: root.title !== ""
                width: parent.width
                text: root.title
                textFormat: Text.PlainText
                color: Theme.text
                elide: Text.ElideRight
                font {
                    family: Theme.fontFamily
                    pixelSize: Theme.fontSizeBody
                    bold: true
                }
            }

            Text {
                visible: root.subtitle !== ""
                width: parent.width
                text: root.subtitle
                textFormat: Text.PlainText
                color: Theme.muted
                elide: Text.ElideRight
                font {
                    family: Theme.fontFamily
                    pixelSize: Theme.fontSizeCaption
                }
            }
        }

        Rectangle {
            id: headerDivider
            visible: textHeader.visible
            anchors {
                top: textHeader.bottom
                topMargin: 6
                left: parent.left
                right: parent.right
            }
            height: 1
            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10)
        }

        Item {
            anchors {
                top: textHeader.visible ? headerDivider.bottom : parent.top
                topMargin: textHeader.visible ? 6 : 0
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            clip: true

            Text {
                width: parent.width
                text: root.textContent
                textFormat: root.mode === "richtext" ? Text.RichText : Text.PlainText
                wrapMode: Text.Wrap
                maximumLineCount: 80
                color: Theme.text
                font {
                    family: root.mode === "richtext" ? Theme.fontFamily : Theme.fontFamilyMonospace
                    pixelSize: Theme.fontSizeBodySecondary
                }
            }
        }
    }

    // Color swatch preview
    Item {
        id: colorContainer
        visible: root.mode === "color"
        anchors.fill: parent
        anchors.margins: 12

        ClippingRectangle {
            id: swatchFrame
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                bottom: colorLabels.visible ? colorLabels.top : parent.bottom
                bottomMargin: colorLabels.visible ? 10 : 0
            }
            radius: Math.max(6, root.cornerRadius - 4)
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14)

            CheckerboardCanvas {
                anchors.fill: parent
                visible: root.swatchColor.a < 0.999
                cellSize: 8
            }

            Rectangle {
                anchors.fill: parent
                color: root.swatchColor
            }
        }

        Column {
            id: colorLabels
            visible: root.title !== "" || root.subtitle !== ""
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            spacing: 2

            Text {
                visible: root.title !== ""
                width: parent.width
                text: root.title
                textFormat: Text.PlainText
                color: Theme.text
                elide: Text.ElideRight
                font {
                    family: Theme.fontFamilyMonospace
                    pixelSize: Theme.fontSizeBody
                    bold: true
                }
            }

            Text {
                visible: root.subtitle !== ""
                width: parent.width
                text: root.subtitle
                textFormat: Text.PlainText
                color: Theme.muted
                elide: Text.ElideRight
                font {
                    family: Theme.fontFamilyMonospace
                    pixelSize: Theme.fontSizeSmall
                }
            }
        }
    }
}
