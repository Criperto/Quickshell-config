// ─────────────────────────────────────────────────────────────────────────────
// LockPowerButtons.qml — Botones de acción de sesión y popup de confirmación fluido
// ─────────────────────────────────────────────────────────────────────────────
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import quickshell 1.0

Item {
    id: root

    property real scaleFactor: 1.0
    property string wallpaperPath: ""
    property Item wallpaperRef: null

    implicitWidth: buttonsRow.implicitWidth
    implicitHeight: buttonsRow.implicitHeight

    readonly property real btnSize: Math.round(44 * root.scaleFactor)
    readonly property real iconSize: Math.round(20 * root.scaleFactor)
    readonly property real btnRadius: Math.round(12 * root.scaleFactor)

    property int confirmingIndex: -1
    property int _prevIdx: -1
    readonly property bool isConfirming: confirmingIndex >= 0

    function setConfirming(newIdx) {
        _prevIdx = confirmingIndex
        confirmingIndex = newIdx
    }

    function executeAction(index) {
        if (index < 0 || index >= buttonsModel.length) return
        var action = buttonsModel[index]
        if (action.cmd && action.cmd.length > 0) {
            Quickshell.execDetached(action.cmd)
        }
        setConfirming(-1)
    }

    readonly property var buttonsModel: [
        {
            icon: "logout.svg",
            cmd: ["sh", "-c", "uwsm stop; loginctl terminate-session $XDG_SESSION_ID"],
            labelKey: "lockscreen.power.logout"
        },
        {
            icon: "suspend.svg",
            cmd: ["systemctl", "suspend"],
            labelKey: "lockscreen.power.suspend"
        },
        {
            icon: "reboot.svg",
            cmd: ["systemctl", "reboot"],
            labelKey: "lockscreen.power.reboot"
        },
        {
            icon: "shutdown.svg",
            cmd: ["systemctl", "poweroff"],
            labelKey: "lockscreen.power.shutdown"
        }
    ]

    // ── BOTONES DE ENERGÍA ──
    Row {
        id: buttonsRow
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        spacing: Math.round(10 * root.scaleFactor)
        z: root.confirmingIndex >= 0 ? 8 : 3

        Repeater {
            id: buttonsRepeater
            model: root.buttonsModel

            delegate: Item {
                id: btn
                required property var modelData
                required property int index

                width: root.btnSize
                height: root.btnSize

                readonly property real absX: root.x + buttonsRow.x + btn.x
                readonly property real absY: root.y + buttonsRow.y + btn.y

                HoverHandler { id: powerHov }
                scale: powerHov.hovered ? 1.08 : 1.0
                Behavior on scale {
                    enabled: Theme.animationsEnabled
                    NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                }

                // Fondo Blur con recorte de wallpaper
                ClippingRectangle {
                    anchors.fill: parent
                    radius: root.btnRadius
                    color: "transparent"

                    Image {
                        source: root.wallpaperPath
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: root.wallpaperRef ? root.wallpaperRef.sourceSize : undefined
                        smooth: true
                        visible: root.wallpaperRef !== null
                        x: root.wallpaperRef ? (root.wallpaperRef.x - btn.absX) : 0
                        y: root.wallpaperRef ? (root.wallpaperRef.y - btn.absY) : 0
                        width:  root.wallpaperRef ? root.wallpaperRef.width : parent.width
                        height: root.wallpaperRef ? root.wallpaperRef.height : parent.height
                        layer.enabled: Theme.animationsEnabled && HyprlandConfig.blurEnabled
                        layer.effect: MultiEffect {
                            blurEnabled: HyprlandConfig.blurEnabled && Theme.animationsEnabled
                            blur: 1.0
                            blurMax: HyprlandConfig.quickshellBlurMax
                        }
                    }
                }

                // Fondo color translúcido
                Rectangle {
                    anchors.fill: parent
                    radius: root.btnRadius
                    color: Qt.hsva(Theme.surface.hsvHue,
                                   Theme.surface.hsvSaturation,
                                   Theme.surface.hsvValue + 0.1,
                                   0.55)
                }

                Image {
                    anchors.centerIn: parent
                    source: Theme.iconsPath + btn.modelData.icon
                    sourceSize: Qt.size(root.iconSize, root.iconSize)
                    width: root.iconSize
                    height: root.iconSize
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: Theme.text
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.confirmingIndex === index) {
                            root.executeAction(index)
                            return
                        }
                        root.setConfirming(index)
                    }
                }

                // Tooltip on Hover
                Timer {
                    id: tipTimer
                    interval: 500
                    repeat: false
                    running: powerHov.hovered && root.confirmingIndex < 0
                    onTriggered: tip.shown = true
                }
                Connections {
                    target: powerHov
                    function onHoveredChanged() {
                        if (!powerHov.hovered) tip.shown = false
                    }
                }
                Connections {
                    target: root
                    function onConfirmingIndexChanged() {
                        if (root.confirmingIndex >= 0) tip.shown = false
                    }
                }

                Item {
                    id: tip
                    property bool shown: false
                    anchors.bottom: parent.top
                    anchors.bottomMargin: Math.round(14 * root.scaleFactor)
                    anchors.horizontalCenter: parent.horizontalCenter

                    width: tipText.implicitWidth + Math.round(16 * root.scaleFactor)
                    height: tipText.implicitHeight + Math.round(14 * root.scaleFactor)
                    opacity: shown ? 1 : 0
                    visible: opacity > 0
                    z: 10

                    Behavior on opacity {
                        enabled: Theme.animationsEnabled
                        NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: Math.round(8 * root.scaleFactor)
                        color: Qt.hsva(Theme.surface.hsvHue,
                                       Theme.surface.hsvSaturation,
                                       Theme.surface.hsvValue + 0.15,
                                       0.88)
                    }

                    Text {
                        id: tipText
                        anchors.centerIn: parent
                        text: I18n.t(btn.modelData.labelKey)
                        color: Theme.text
                        font {
                            family: Theme.fontFamily
                            pixelSize: Math.round(12 * root.scaleFactor)
                        }
                    }
                }
            }
        }
    }

    // ── POPUP DE CONFIRMACIÓN FLUIDO (Compartido) ──
    Item {
        id: confirmPopup
        readonly property int idx: root.confirmingIndex
        readonly property var targetBtn: idx >= 0 ? buttonsRepeater.itemAt(idx) : null

        readonly property real targetX: targetBtn ? (buttonsRow.x + targetBtn.x + targetBtn.width / 2) : 0
        readonly property real targetY: targetBtn ? (buttonsRow.y + targetBtn.y) : 0

        property real _lastX: 0
        property real _lastY: 0
        onTargetXChanged: if (targetX > 0) _lastX = targetX
        onTargetYChanged: if (targetY > 0) _lastY = targetY
        readonly property real effX: idx >= 0 ? targetX : _lastX
        readonly property real effY: idx >= 0 ? targetY : _lastY

        readonly property real sidePadding: Math.round(12 * root.scaleFactor)

        function clampX(rawX, w) {
            return Math.max(sidePadding, Math.min(root.width - w - sidePadding, rawX))
        }

        visible: opacity > 0
        opacity: idx >= 0 ? 1 : 0
        z: 11

        width:  confirmPopupCol.implicitWidth + Math.round(32 * root.scaleFactor)
        height: confirmPopupCol.implicitHeight + Math.round(28 * root.scaleFactor)
        scale: idx >= 0 ? 1 : 0
        transformOrigin: Item.Bottom

        function snapTo(centerX, centerY) {
            xAnim.stop()
            yAnim.stop()
            x = clampX(centerX - width / 2, width)
            y = centerY - height - Math.round(16 * root.scaleFactor)
        }

        function slideTo(centerX, centerY) {
            xAnim.stop()
            yAnim.stop()
            var targetXRaw = centerX - width / 2
            xAnim.from = x
            xAnim.to   = clampX(targetXRaw, width)
            yAnim.from = y
            yAnim.to   = centerY - height - Math.round(16 * root.scaleFactor)
            xAnim.restart()
            yAnim.restart()
        }

        NumberAnimation {
            id: xAnim
            target: confirmPopup
            property: "x"
            duration: 280
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            id: yAnim
            target: confirmPopup
            property: "y"
            duration: 280
            easing.type: Easing.OutCubic
        }

        onIdxChanged: {
            if (idx < 0) return
            var newBtn = buttonsRepeater.itemAt(idx)
            if (!newBtn) return
            var newCenterX = buttonsRow.x + newBtn.x + newBtn.width / 2
            var newCenterY = buttonsRow.y + newBtn.y
            if (root._prevIdx >= 0 && root._prevIdx !== idx) {
                slideTo(newCenterX, newCenterY)
            } else {
                snapTo(newCenterX, newCenterY)
            }
        }

        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }
        Behavior on scale {
            enabled: Theme.animationsEnabled
            SpringAnimation { spring: 16; damping: 0.90; mass: 0.6 }
        }

        readonly property real absX: root.x + confirmPopup.x
        readonly property real absY: root.y + confirmPopup.y

        // Fondo blur
        ClippingRectangle {
            anchors.fill: parent
            radius: Math.round(10 * root.scaleFactor)
            color: "transparent"
            Image {
                source: root.wallpaperPath
                fillMode: Image.PreserveAspectCrop
                sourceSize: root.wallpaperRef ? root.wallpaperRef.sourceSize : undefined
                smooth: true
                visible: root.wallpaperRef !== null
                x: root.wallpaperRef ? (root.wallpaperRef.x - confirmPopup.absX) : 0
                y: root.wallpaperRef ? (root.wallpaperRef.y - confirmPopup.absY) : 0
                width:  root.wallpaperRef ? root.wallpaperRef.width : parent.width
                height: root.wallpaperRef ? root.wallpaperRef.height : parent.height
                layer.enabled: Theme.animationsEnabled && HyprlandConfig.blurEnabled
                layer.effect: MultiEffect {
                    blurEnabled: HyprlandConfig.blurEnabled && Theme.animationsEnabled
                    blur: 1.0
                    blurMax: HyprlandConfig.quickshellBlurMax
                }
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: Math.round(10 * root.scaleFactor)
            color: Qt.hsva(Theme.surface.hsvHue,
                           Theme.surface.hsvSaturation,
                           Theme.surface.hsvValue + 0.12,
                           0.65)
        }

        // Triángulo indicador hacia el botón activo
        Canvas {
            id: popupArrow
            width: Math.round(14 * root.scaleFactor)
            height: Math.round(10 * root.scaleFactor)
            anchors.bottom: parent.bottom
            anchors.bottomMargin: -height

            readonly property real targetAbsoluteX: confirmPopup.targetBtn
                ? (buttonsRow.x + confirmPopup.targetBtn.x + confirmPopup.targetBtn.width / 2)
                : (confirmPopup.x + confirmPopup.width / 2)

            x: Math.max(8, Math.min(confirmPopup.width - width - 8, targetAbsoluteX - confirmPopup.x - width / 2))

            Behavior on x {
                enabled: Theme.animationsEnabled
                SpringAnimation { spring: 4.0; damping: 0.65; epsilon: 0.25 }
            }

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
                                         Theme.surface.hsvValue + 0.12,
                                         0.65)
                ctx.fill()
            }
            Component.onCompleted: requestPaint()
        }

        ColumnLayout {
            id: confirmPopupCol
            anchors.centerIn: parent
            spacing: Math.round(8 * root.scaleFactor)

            Text {
                id: confirmPopupText
                Layout.alignment: Qt.AlignHCenter
                text: I18n.t("lockscreen.power.confirm_title")
                color: Theme.text
                font {
                    family: Theme.fontFamily
                    pixelSize: Math.round(12 * root.scaleFactor)
                }
            }

            Rectangle {
                id: confirmPopupBtn
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: confirmPopupBtnText.implicitWidth + Math.round(32 * root.scaleFactor)
                implicitHeight: Math.round(32 * root.scaleFactor)
                radius: Math.round(8 * root.scaleFactor)
                color: confirmPopupMA.pressed
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.65)
                    : confirmPopupHov.hovered
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                        : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                scale: confirmPopupMA.pressed ? 0.94 : 1.0

                Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 80 } }
                Behavior on scale { enabled: Theme.animationsEnabled; NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }

                HoverHandler { id: confirmPopupHov }

                Text {
                    id: confirmPopupBtnText
                    anchors.centerIn: parent
                    text: I18n.t("lockscreen.power.confirm_button")
                    color: Theme.accent
                    font {
                        pixelSize: Math.round(12 * root.scaleFactor)
                        bold: true
                        family: Theme.fontFamily
                    }
                }

                MouseArea {
                    id: confirmPopupMA
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.executeAction(confirmPopup.idx)
                    }
                }
            }
        }
    }
}
