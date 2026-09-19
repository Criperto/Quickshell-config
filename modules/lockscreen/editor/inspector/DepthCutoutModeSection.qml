import QtQuick
import QtQuick.Layouts
import quickshell 1.0
import "../controls"
import "../.."

ColumnLayout {
    id: root

    required property var stateRef
    property real screenWidth: 1920
    property real screenHeight: 1080

    readonly property string curMode: (root.stateRef && root.stateRef.depthCutoutMode) ? root.stateRef.depthCutoutMode : "normal"
    readonly property int curThreshold: (root.stateRef && root.stateRef.depthCutoutThreshold !== undefined) ? root.stateRef.depthCutoutThreshold : 50
    readonly property bool isGroupSelected: root.stateRef && root.stateRef.selectedObject && root.stateRef.selectedObject.type === "group"

    readonly property var targetMask: (root.stateRef && root.stateRef.selectedObjectId)
        ? root.stateRef.getWallpaperMaskForObject(root.stateRef.selectedObjectId)
        : null

    readonly property string maskPath: {
        if (!targetMask) return ""
        var selObj = root.stateRef ? root.stateRef.selectedObject : null
        var sTarget = (targetMask && targetMask.targetScreen && targetMask.targetScreen !== "all")
            ? targetMask.targetScreen
            : (selObj && selObj.targetScreen && selObj.targetScreen !== "all" ? selObj.targetScreen : (root.stateRef && root.stateRef.activeScreen ? root.stateRef.activeScreen.name : ""))

        if (root.stateRef && root.stateRef.getMaskForScreen) {
            var m = root.stateRef.getMaskForScreen(sTarget || root.stateRef.activeScreen)
            if (m && m !== "") return m
        }
        if (typeof WallpaperMaskService === "undefined") return ""
        var wp = ""
        if (root.stateRef && root.stateRef.getWallpaperForScreen) {
            wp = root.stateRef.getWallpaperForScreen(sTarget || root.stateRef.activeScreen)
        } else if (root.stateRef && root.stateRef.getWallpaperForActiveScreen) {
            wp = root.stateRef.getWallpaperForActiveScreen()
        }
        if (!wp || wp === "") return ""
        var mName = targetMask.maskModelName || WallpaperMaskService.defaultModel
        var inv = targetMask.invertMask ?? false
        var chokeVal = (targetMask.maskChoke !== undefined && targetMask.maskChoke !== null) ? targetMask.maskChoke : 1.5
        return WallpaperMaskService.getMaskPath(wp, mName, inv, chokeVal)
    }

    readonly property real curOcclusion: {
        if (!maskPath || maskPath === "" || typeof WallpaperMaskService === "undefined" || !root.stateRef) return 0.0
        var sW = root.screenWidth > 0 ? root.screenWidth : 1920
        var sH = root.screenHeight > 0 ? root.screenHeight : 1080

        if (root.isGroupSelected) {
            // Límites para grupos: calcular el bounding box acumulado de los hijos
            var grpId = root.stateRef.selectedObjectId
            var minU = 1.0, maxU = 0.0, minV = 1.0, maxV = 0.0
            var count = 0
            var objs = root.stateRef.objects || []
            for (var i = 0; i < objs.length; i++) {
                var o = objs[i]
                if (o.groupId === grpId && o.visible !== false) {
                    var ox = o.posX_ratio ?? 0.5
                    var oy = o.posY_ratio ?? 0.5
                    var ow = ((o.activeContentWidth > 0 ? o.activeContentWidth : (o.baseWidth || 200)) * (o.scaleX || 1.0) * (o.uniformScale || 1.0)) / sW
                    var oh = ((o.activeContentHeight > 0 ? o.activeContentHeight : (o.baseHeight || 100)) * (o.scaleY || 1.0) * (o.uniformScale || 1.0)) / sH
                    minU = Math.min(minU, ox - ow / 2)
                    maxU = Math.max(maxU, ox + ow / 2)
                    minV = Math.min(minV, oy - oh / 2)
                    maxV = Math.max(maxV, oy + oh / 2)
                    count++
                }
            }
            if (count > 0 && maxU > minU && maxV > minV) {
                return WallpaperMaskService.getOcclusionRatio(maskPath, minU, minV, maxU, maxV)
            }
        }

        var rx = root.stateRef.posX_ratio ?? 0.5
        var ry = root.stateRef.posY_ratio ?? 0.5
        var baseW = (root.stateRef.activeContentWidth > 0 ? root.stateRef.activeContentWidth : (root.stateRef.baseWidth || 200))
        var baseH = (root.stateRef.activeContentHeight > 0 ? root.stateRef.activeContentHeight : (root.stateRef.baseHeight || 100))
        var sx = (root.stateRef.scaleX || 1.0) * (root.stateRef.uniformScale || 1.0)
        var sy = (root.stateRef.scaleY || 1.0) * (root.stateRef.uniformScale || 1.0)
        var nw = (baseW * sx) / sW
        var nh = (baseH * sy) / sH

        var u0 = rx - nw / 2
        var u1 = rx + nw / 2
        var v0 = ry - nh / 2
        var v1 = ry + nh / 2
        return WallpaperMaskService.getOcclusionRatio(maskPath, u0, v0, u1, v1)
    }

    readonly property bool isOverLimit: curOcclusion > (root.curThreshold / 100.0)

    Layout.fillWidth: true
    spacing: 8

    SectionDivider {
        label: I18n.t("lockscreen.editor.depth_cutout.title") || "Recorte de Profundidad (Depth Effect)"
    }

    Text {
        text: root.isGroupSelected
            ? "Configura el comportamiento de recorte de profundidad para todos los elementos contenidos en este grupo."
            : (I18n.t("lockscreen.editor.depth_cutout.subtitle") || "Comportamiento del recorte cuando este elemento está dentro de la máscara del fondo.")
        color: Theme.muted
        font { family: Theme.fontFamily; pixelSize: 10 }
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }

    // ── Tarjetas de Selección de Modo (Normal vs Límite Configurable) ──
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 5

        // Opción 1: Modo Normal
        Rectangle {
            id: normalCard
            Layout.fillWidth: true
            height: 44
            radius: 8
            readonly property bool isSelected: root.curMode === "normal"

            color: isSelected
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
            border.color: isSelected ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
            border.width: 1

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8

                Rectangle {
                    width: 10
                    height: 10
                    radius: 5
                    color: normalCard.isSelected ? Theme.accent : "transparent"
                    border.color: normalCard.isSelected ? Theme.accent : Theme.muted
                    border.width: 1.5
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: I18n.t("lockscreen.editor.depth_cutout.mode_normal") || "Normal"
                        color: normalCard.isSelected ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                    }

                    Text {
                        text: I18n.t("lockscreen.editor.depth_cutout.mode_normal_desc") || "Recorta siempre detrás del sujeto en primer plano."
                        color: Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 8 }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.stateRef && root.stateRef.selectedObjectId) {
                        root.stateRef.setDepthCutoutMode(root.stateRef.selectedObjectId, "normal")
                    }
                }
            }
        }

        // Opción 2: Modo Límite Automático / Umbral
        Rectangle {
            id: limit50Card
            Layout.fillWidth: true
            height: 44
            radius: 8
            readonly property bool isSelected: root.curMode === "limit_50"

            color: isSelected
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
            border.color: isSelected ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
            border.width: 1

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8

                Rectangle {
                    width: 10
                    height: 10
                    radius: 5
                    color: limit50Card.isSelected ? Theme.accent : "transparent"
                    border.color: limit50Card.isSelected ? Theme.accent : Theme.muted
                    border.width: 1.5
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    RowLayout {
                        spacing: 6
                        Text {
                            text: (I18n.t("lockscreen.editor.depth_cutout.mode_limit_50") || "Límite") + " (" + root.curThreshold + "%)"
                            color: limit50Card.isSelected ? Theme.accent : Theme.text
                            font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                        }
                        Rectangle {
                            width: 38
                            height: 15
                            radius: 4
                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                            border.color: Theme.accent
                            border.width: 1
                            Text {
                                anchors.centerIn: parent
                                text: "SMART"
                                color: Theme.accent
                                font { family: Theme.fontFamily; pixelSize: 8; bold: true }
                            }
                        }
                    }

                    Text {
                        text: "Deja de recortar y pasa al frente si el sujeto tapa más del " + root.curThreshold + "%."
                        color: Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 8 }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (root.stateRef && root.stateRef.selectedObjectId) {
                        root.stateRef.setDepthCutoutMode(root.stateRef.selectedObjectId, "limit_50")
                    }
                }
            }
        }
    }

    // ── Deslizador de Umbral Porcentual ──
    KitchenSinkSlider {
        visible: root.curMode === "limit_50"
        label: I18n.t("lockscreen.editor.depth_cutout.threshold_label") || "Umbral de Oclusión Máxima"
        value: root.curThreshold
        from: 5
        to: 95
        stepSize: 1
        suffix: "%"
        onValueModified: val => {
            if (root.stateRef && root.stateRef.selectedObjectId) {
                root.stateRef.setDepthCutoutThreshold(root.stateRef.selectedObjectId, Math.round(val))
            }
        }
    }

    // ── Indicador de Oclusión en Vivo ──
    Rectangle {
        Layout.fillWidth: true
        height: 28
        radius: 6
        visible: root.maskPath !== ""
        color: root.curMode === "limit_50" && root.isOverLimit
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
            : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.40)
        border.color: root.curMode === "limit_50" && root.isOverLimit
            ? Theme.accent
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            spacing: 6

            Rectangle {
                width: 6; height: 6; radius: 3
                color: root.curMode === "limit_50" && root.isOverLimit
                    ? Theme.accent
                    : (root.curOcclusion > 0 ? Theme.warning : Theme.muted)
            }

            Text {
                text: {
                    var pct = Math.round(root.curOcclusion * 100)
                    if (root.curMode === "limit_50" && root.isOverLimit) {
                        var templOver = I18n.t("lockscreen.editor.depth_cutout.status_disabled") || "Oclusión: %1% (Recorte desactivado por superar %2%)"
                        return templOver.replace("%1", "" + pct).replace("%2", "" + root.curThreshold)
                    }
                    var templAct = I18n.t("lockscreen.editor.depth_cutout.status_active") || "Oclusión: %1%"
                    return templAct.replace("%1", "" + pct)
                }
                color: root.curMode === "limit_50" && root.isOverLimit ? Theme.accent : Theme.text
                font { family: Theme.fontFamily; pixelSize: 9; bold: root.curMode === "limit_50" && root.isOverLimit }
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }
    }
}
