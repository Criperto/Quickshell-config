import QtQuick
import QtQuick.Shapes
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import CripertoShell 1.0

Item {
    id: root

    required property var stateRef
    property real screenWidth: 1920
    property real screenHeight: 1080

    anchors.fill: parent
    visible: opacity > 0.001
    opacity: (root.hasActiveConnection && root.stateRef && root.stateRef.showMaskConnections && root.stateRef.hudVisible && !root.stateRef.isInteracting) ? 1.0 : 0.0

    Behavior on opacity {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
    }

    z: 50 // Por encima de las guías y selección, por debajo del gizmo y paneles

    readonly property var selObj: root.stateRef ? root.stateRef.selectedObject : null
    readonly property bool isWallpaperBlurred: (typeof LockscreenConfig !== "undefined" && LockscreenConfig.blurWallpaper)

    function _resolveMaskScreenName(maskObj, targetObj) {
        var raw = ""
        if (maskObj && maskObj.targetScreen && maskObj.targetScreen !== "" && maskObj.targetScreen !== "all") {
            raw = maskObj.targetScreen
        } else if (targetObj && targetObj.targetScreen && targetObj.targetScreen !== "" && targetObj.targetScreen !== "all") {
            raw = targetObj.targetScreen
        }
        if (raw === "primary") {
            return (typeof Quickshell !== "undefined" && Quickshell.screens && Quickshell.screens.length > 0)
                ? (Quickshell.screens[0].name || "")
                : ""
        }
        if (raw !== "") return raw
        return (root.stateRef && root.stateRef.activeScreen && root.stateRef.activeScreen.name)
            ? root.stateRef.activeScreen.name
            : ""
    }

    function isMaskSuppressedForPair(maskObj, targetObj) {
        if (root.isWallpaperBlurred) return true
        if (!maskObj || maskObj.type !== "wallpaper_mask" || typeof WallpaperConfig === "undefined") return false
        var sName = root._resolveMaskScreenName(maskObj, targetObj)
        if (sName === "") return false
        return WallpaperConfig.isVideoFile(WallpaperConfig.getWallpaperForMonitor(sName))
    }

    // Lista reactiva de conexiones activas máscara <-> objetivo
    readonly property var activeConnections: {
        var _mw = (typeof WallpaperConfig !== "undefined") ? WallpaperConfig.monitorWallpapers : null
        var list = []
        if (!selObj || !root.stateRef || !root.stateRef.objects) return list

        if (selObj.isMask) {
            var targets = selObj.maskTargetIds || (selObj.maskTargetId ? [selObj.maskTargetId] : [])
            for (var t = 0; t < targets.length; t++) {
                var tObj = root.stateRef.getObjectById(targets[t])
                if (tObj && !root.isMaskSuppressedForPair(selObj, tObj)) {
                    list.push({ mask: selObj, target: tObj })
                }
            }
        } else {
            // Si el objeto seleccionado es objetivo de una o más máscaras
            for (var i = 0; i < root.stateRef.objects.length; i++) {
                var o = root.stateRef.objects[i]
                if (o.isMask) {
                    var oTargets = o.maskTargetIds || (o.maskTargetId ? [o.maskTargetId] : [])
                    if (oTargets.indexOf(selObj.id) !== -1 && !root.isMaskSuppressedForPair(o, selObj)) {
                        list.push({ mask: o, target: selObj })
                    }
                }
            }
        }
        return list
    }

    readonly property bool hasActiveConnection: activeConnections.length > 0

    Repeater {
        model: root.activeConnections

        delegate: Item {
            id: connDelegate
            required property var modelData

            readonly property var maskObj: modelData.mask
            readonly property var targetObj: modelData.target

            // Coordenadas en pantalla
            readonly property real mX: maskObj ? Math.round((maskObj.posX_ratio ?? 0.5) * root.screenWidth) : 0
            readonly property real mY: maskObj ? Math.round((maskObj.posY_ratio ?? 0.5) * root.screenHeight) : 0

            readonly property real tX: targetObj ? Math.round((targetObj.posX_ratio ?? 0.5) * root.screenWidth) : 0
            readonly property real tY: targetObj ? Math.round((targetObj.posY_ratio ?? 0.5) * root.screenHeight) : 0

            readonly property real midX: (mX + tX) / 2
            readonly property real midY: (mY + tY) / 2

            anchors.fill: parent

            // Curva Bézier discontinua conectora
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                antialiasing: true
                smooth: true

                ShapePath {
                    strokeColor: Theme.accent
                    strokeWidth: 2
                    strokeStyle: ShapePath.DashLine
                    dashPattern: [6, 4]
                    fillColor: "transparent"

                    startX: connDelegate.mX
                    startY: connDelegate.mY

                    PathCubic {
                        x: connDelegate.tX
                        y: connDelegate.tY
                        control1X: connDelegate.mX
                        control1Y: connDelegate.midY
                        control2X: connDelegate.tX
                        control2Y: connDelegate.midY
                    }
                }
            }

            // Nodo Origen: Máscara
            Item {
                x: Math.round(connDelegate.mX - width / 2)
                y: Math.round(connDelegate.mY - height / 2)
                width: 14
                height: 14

                Rectangle {
                    anchors.fill: parent
                    radius: 7
                    color: Theme.surface
                    border.color: Theme.warning
                    border.width: 2
                }

                // Pill con nombre de la máscara
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.top
                    anchors.bottomMargin: 4
                    implicitWidth: maskLbl.implicitWidth + 10
                    height: 18
                    radius: 9
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.90)
                    border.color: Theme.warning
                    border.width: 1

                    Text {
                        id: maskLbl
                        anchors.centerIn: parent
                        text: ((connDelegate.maskObj && connDelegate.maskObj.maskMode === "clipping") ? "✂ " : "◩ ") + (connDelegate.maskObj ? (connDelegate.maskObj.name || I18n.t("lockscreen.editor.hud.mask_node", "Mask")) : "")
                        color: Theme.warning
                        font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                    }
                }
            }

            // Nodo Destino: Objetivo
            Item {
                x: Math.round(connDelegate.tX - width / 2)
                y: Math.round(connDelegate.tY - height / 2)
                width: 14
                height: 14

                Rectangle {
                    anchors.fill: parent
                    radius: 7
                    color: Theme.surface
                    border.color: Theme.accent
                    border.width: 2
                }

                // Pill con nombre del objetivo
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.bottom
                    anchors.topMargin: 4
                    implicitWidth: targetLbl.implicitWidth + 10
                    height: 18
                    radius: 9
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.90)
                    border.color: Theme.accent
                    border.width: 1

                    Text {
                        id: targetLbl
                        anchors.centerIn: parent
                        text: "🎯 " + (connDelegate.targetObj ? (connDelegate.targetObj.name || I18n.t("lockscreen.editor.hud.target_node", "Target")) : "")
                        color: Theme.accent
                        font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                    }
                }
            }

            // Badge Central en Punto Medio
            Rectangle {
                x: Math.round(connDelegate.midX - width / 2)
                y: Math.round(connDelegate.midY - height / 2)
                implicitWidth: midRow.implicitWidth + 16
                height: 24
                radius: 12
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 0.95)
                border.color: Theme.accent
                border.width: 1

                layer.enabled: root.visible && !GamemodeService.gamemodeActive
                layer.effect: MultiEffect {
                    shadowEnabled: !GamemodeService.gamemodeActive
                    shadowColor: "#80000000"
                    shadowBlur: 0.5
                    shadowVerticalOffset: 4
                    shadowHorizontalOffset: 0
                }

                RowLayout {
                    id: midRow
                    anchors.centerIn: parent
                    spacing: 6

                    Image {
                        source: Theme.iconsPath + "adjust.svg"
                        sourceSize: Qt.size(12, 12)
                        Layout.preferredWidth: 12
                        Layout.preferredHeight: 12
                        fillMode: Image.PreserveAspectFit
                        layer.enabled: root.visible
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.accent
                        }
                    }

                    Text {
                        text: I18n.t("lockscreen.editor.hud.depth_mask_title", "Depth Mask")
                        color: Theme.text
                        font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                    }
                }
            }
        }
    }
}
