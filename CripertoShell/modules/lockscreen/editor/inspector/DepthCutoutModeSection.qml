import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0
import "../controls"
import "../../widgets"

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

        var wp = ""
        if (root.stateRef && root.stateRef.getWallpaperForScreen) {
            wp = root.stateRef.getWallpaperForScreen(sTarget || root.stateRef.activeScreen)
        } else if (root.stateRef && root.stateRef.getWallpaperForActiveScreen) {
            wp = root.stateRef.getWallpaperForActiveScreen()
        }
        if (wp && wp !== "" && typeof WallpaperMaskService !== "undefined") {
            var effModel = WallpaperMaskService.getEffectiveModelForWallpaper(wp, targetMask.maskModelName || WallpaperMaskService.defaultModel)
            var inv = targetMask.invertMask ?? false
            var chokeVal = (targetMask.maskChoke !== undefined && targetMask.maskChoke !== null) ? targetMask.maskChoke : 1.5
            var exactMask = WallpaperMaskService.getMaskPath(wp, effModel, inv, chokeVal)
            if (exactMask && exactMask !== "") return exactMask
        }
        if (root.stateRef && root.stateRef.getMaskForScreen) {
            var m = root.stateRef.getMaskForScreen(sTarget || root.stateRef.activeScreen)
            if (m && m !== "") return m
        }
        return ""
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
                    var dims = WidgetRegistry.getVisualGraphicDimensions(o)
                    var ow = dims.width / sW
                    var oh = dims.height / sH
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
        var dims = WidgetRegistry.getVisualGraphicDimensions(root.stateRef)
        var nw = dims.width / sW
        var nh = dims.height / sH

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
        label: I18n.t("lockscreen.editor.depth_cutout.title", "Depth Effect Cutout")
    }

    Text {
        text: root.isGroupSelected
            ? I18n.t("lockscreen.editor.depth_cutout.group_subtitle", "Configures depth cutout behavior for all elements contained in this group.")
            : I18n.t("lockscreen.editor.depth_cutout.subtitle", "Clipping behavior when this element is inside the wallpaper mask.")
        color: Theme.muted
        font { family: Theme.fontFamily; pixelSize: 10 }
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }

    // Tarjetas de Selección de Modo (Normal vs Límite Configurable)
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 5

        // Opción 1: Modo Normal
        Rectangle {
            id: normalCard
            Layout.fillWidth: true
            height: 44
            radius: 10
            readonly property bool isSelected: root.curMode === "normal"

            color: isSelected
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
            border.color: isSelected ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
            border.width: 1

            HoverHandler { id: normalCardHov }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8

                RadioIndicator {
                    Layout.alignment: Qt.AlignVCenter
                    checked: normalCard.isSelected
                    hovered: normalCardHov.hovered
                    pressed: normalCardMA.pressed
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    Text {
                        text: I18n.t("lockscreen.editor.depth_cutout.mode_normal", "Normal")
                        color: normalCard.isSelected ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                    }

                    Text {
                        text: I18n.t("lockscreen.editor.depth_cutout.mode_normal_desc", "Always clip behind foreground subject.")
                        color: Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 8 }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }

            MouseArea {
                id: normalCardMA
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
            radius: 10
            readonly property bool isSelected: root.curMode === "limit_50"

            color: isSelected
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.20)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
            border.color: isSelected ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
            border.width: 1

            HoverHandler { id: limit50CardHov }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8

                RadioIndicator {
                    Layout.alignment: Qt.AlignVCenter
                    checked: limit50Card.isSelected
                    hovered: limit50CardHov.hovered
                    pressed: limit50CardMA.pressed
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 1

                    RowLayout {
                        spacing: 6
                        Text {
                            text: I18n.t("lockscreen.editor.depth_cutout.limit_fmt", "%1 (%2%)").replace("%1", I18n.t("lockscreen.editor.depth_cutout.mode_limit_50", "Limit")).replace("%2", root.curThreshold)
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
                        text: I18n.t("lockscreen.editor.depth_cutout.mode_limit_desc_dyn", "Stops clipping and pops to front if over %1% (evaluates character-by-character on clocks and text).").replace("%1", root.curThreshold)
                        color: Theme.muted
                        font { family: Theme.fontFamily; pixelSize: 8 }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }
            }

            MouseArea {
                id: limit50CardMA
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

    // Deslizador de Umbral Porcentual
    KitchenSinkSlider {
        visible: root.curMode === "limit_50"
        label: I18n.t("lockscreen.editor.depth_cutout.threshold_label", "Maximum Occlusion Threshold")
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

    // Indicador de Oclusión en Vivo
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
                        var templOver = I18n.t("lockscreen.editor.depth_cutout.status_disabled", "Occlusion: %1% (Clipping disabled over %2%)")
                        return templOver.replace("%1", "" + pct).replace("%2", "" + root.curThreshold)
                    }
                    var templAct = I18n.t("lockscreen.editor.depth_cutout.status_active", "Occlusion: %1%")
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
