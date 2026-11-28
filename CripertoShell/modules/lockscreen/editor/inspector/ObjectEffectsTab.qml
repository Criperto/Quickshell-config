import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0
import "../controls"
import "../.."
import "."

ColumnLayout {
    id: root

    required property var stateRef
    property real screenWidth: 1920
    property real screenHeight: 1080
    property bool isCurrentLocked: false
    property bool isGlobalParallaxEnabled: true

    readonly property var selObj: root.stateRef ? root.stateRef.selectedObject : null
    readonly property string objType: selObj ? (selObj.type || "") : ""
    readonly property bool isWallpaperMask: objType === "wallpaper_mask"
    readonly property bool isMask: !!(root.stateRef && root.stateRef.isMask)
    readonly property bool has3DPerspective: !!(root.stateRef && (Math.abs(root.stateRef.perspectiveX) > 0.1 || Math.abs(root.stateRef.perspectiveY) > 0.1))

    Layout.fillWidth: true
    spacing: 8
    enabled: !root.isCurrentLocked
    opacity: root.isCurrentLocked ? 0.45 : 1.0

    // Aviso si se selecciona wallpaper_mask
    Rectangle {
        visible: root.isWallpaperMask
        Layout.fillWidth: true
        implicitHeight: wmInfoTxt.implicitHeight + 20
        radius: 8
        color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.12)
        border.color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.35)
        border.width: 1

        Text {
            id: wmInfoTxt
            anchors { fill: parent; margins: 10 }
            text: I18n.t("lockscreen.editor.fx.ai_mask_note", "The AI depth mask adapts automatically to the background. Configure model, choke and edge blur from the Design tab.")
            color: Theme.text
            font { family: Theme.fontFamily; pixelSize: 10 }
            wrapMode: Text.WordWrap
        }
    }

    // 1. Desenfoque
    InspectorCard {
        visible: !root.isWallpaperMask && !root.isMask
        title: I18n.t("lockscreen.editor.fx.bg_blur", "Background Blur")
        iconName: "adjust.svg"
        badgeText: (root.stateRef && root.stateRef.blurEnabled) ? "ON" : "OFF"
        badgeAccent: !!(root.stateRef && root.stateRef.blurEnabled)
        expanded: !!(root.stateRef && root.stateRef.blurEnabled)

        EffectsSection {
            stateRef: root.stateRef
            isGlobalParallaxEnabled: root.isGlobalParallaxEnabled
            sectionFilter: "blur"
        }
    }

    // 2. Liquid Glass
    InspectorCard {
        visible: !root.isWallpaperMask && !root.isMask
        title: I18n.t("lockscreen.editor.fx.liquid_glass", "Liquid Glass (Refraction)")
        iconName: "high-quality.svg"
        badgeText: (root.stateRef && root.stateRef.liquidGlassEnabled) ? "ON" : "OFF"
        badgeAccent: !!(root.stateRef && root.stateRef.liquidGlassEnabled)
        expanded: !!(root.stateRef && root.stateRef.liquidGlassEnabled)

        EffectsSection {
            stateRef: root.stateRef
            isGlobalParallaxEnabled: root.isGlobalParallaxEnabled
            sectionFilter: "liquid_glass"
        }
    }

    // 3. Sombra Proyectada
    InspectorCard {
        visible: !root.isWallpaperMask && !root.isMask
        title: I18n.t("lockscreen.editor.fx.drop_shadow", "Drop Shadow")
        iconName: "dock.svg"
        badgeText: (root.stateRef && root.stateRef.shadowEnabled) ? "ON" : "OFF"
        badgeAccent: !!(root.stateRef && root.stateRef.shadowEnabled)
        expanded: !!(root.stateRef && root.stateRef.shadowEnabled)

        EffectsSection {
            stateRef: root.stateRef
            isGlobalParallaxEnabled: root.isGlobalParallaxEnabled
            sectionFilter: "shadow"
        }
    }

    // 4. Parallax del Fondo
    InspectorCard {
        visible: !root.isWallpaperMask
        title: I18n.t("lockscreen.editor.fx.parallax_track", "Parallax Tracking")
        iconName: "wallpaper.svg"
        badgeText: (root.isGlobalParallaxEnabled && root.stateRef && root.stateRef.parallaxFollow) ? (root.stateRef.parallaxFactor.toFixed(1) + "x") : "OFF"
        badgeAccent: !!(root.isGlobalParallaxEnabled && root.stateRef && root.stateRef.parallaxFollow)
        expanded: !!(root.isGlobalParallaxEnabled && root.stateRef && root.stateRef.parallaxFollow)

        EffectsSection {
            stateRef: root.stateRef
            isGlobalParallaxEnabled: root.isGlobalParallaxEnabled
            sectionFilter: "parallax"
        }
    }

    // 5. Perspectiva 3D
    InspectorCard {
        visible: !root.isWallpaperMask
        title: I18n.t("lockscreen.editor.fx.persp_3d", "3D Perspective")
        iconName: "table.svg"
        badgeText: root.has3DPerspective ? "3D" : ""
        badgeAccent: root.has3DPerspective
        expanded: root.has3DPerspective

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.fx.tilt_x", "Horizontal Tilt (X)")
            propertyKey: "perspectiveX"
            stateRef: root.stateRef
            value: root.stateRef ? root.stateRef.perspectiveX : 0
            from: -60; to: 60; stepSize: 1; suffix: "°"
            onValueModified: val => { if (root.stateRef) root.stateRef.perspectiveX = val }
        }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.fx.tilt_y", "Vertical Tilt (Y)")
            propertyKey: "perspectiveY"
            stateRef: root.stateRef
            value: root.stateRef ? root.stateRef.perspectiveY : 0
            from: -60; to: 60; stepSize: 1; suffix: "°"
            onValueModified: val => { if (root.stateRef) root.stateRef.perspectiveY = val }
        }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.fx.focal_dist", "Focal Distance")
            propertyKey: "perspectiveDistance"
            stateRef: root.stateRef
            value: root.stateRef ? root.stateRef.perspectiveDistance : 1000
            from: 200; to: 2000; stepSize: 25; suffix: " px"
            onValueModified: val => { if (root.stateRef) root.stateRef.perspectiveDistance = val }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 28
            radius: 7
            color: rst3dHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
            border.width: 1
            HoverHandler { id: rst3dHov }
            RowLayout {
                anchors.centerIn: parent
                spacing: 6
                Image {
                    width: 12; height: 12
                    source: Theme.iconsPath + "refresh.svg"
                    sourceSize: Qt.size(12, 12)
                    layer.enabled: root.visible && !GamemodeService.gamemodeActive
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                }
                Text {
                    text: I18n.t("lockscreen.editor.fx.reset_persp", "Reset Perspective")
                    color: Theme.accent
                    font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: if (root.stateRef) root.stateRef.resetActiveObjectPerspective()
            }
        }
    }

    // 6. Máscaras y Profundidad
    InspectorCard {
        visible: !root.isWallpaperMask && root.objType !== "group"
        title: I18n.t("lockscreen.editor.fx.mask_depth", "Mask & Depth")
        iconName: "crop.svg"
        badgeText: root.isMask ? ((root.stateRef && root.stateRef.maskMode === "clipping") ? "Clip" : "Cut") : ""
        badgeAccent: root.isMask
        expanded: root.isMask || !!(root.stateRef && root.stateRef.isSelectedObjectWallpaperMaskTarget)

        MaskingSection {
            stateRef: root.stateRef
        }

        DepthCutoutModeSection {
            visible: !!(root.stateRef && root.stateRef.isSelectedObjectWallpaperMaskTarget)
            stateRef: root.stateRef
            screenWidth: root.screenWidth
            screenHeight: root.screenHeight
        }
    }
}
