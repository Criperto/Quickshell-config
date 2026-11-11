import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0
import ".."

Item {
    id: root

    required property var stateRef
    property real screenWidth: parent ? parent.width : 1920
    property real screenHeight: parent ? parent.height : 1080

    anchors.fill: parent
    z: 900 // Entre el canvas y los paneles flotantes
    visible: root.stateRef && root.stateRef.hudVisible

    readonly property real zoomLevel: (root.stateRef && root.stateRef.canvasZoom > 0.001) ? root.stateRef.canvasZoom : 1.0
    readonly property real guideScale: Math.max(0.15, Math.min(1.25, 1.0 / zoomLevel))

    // ─────────────────────────────────────────────────────────────────────────
    // 1. LÍNEAS GUÍA MAGNÉTICAS INTELIGENTES (SMART GUIDES ESTILO FIGMA)
    // ─────────────────────────────────────────────────────────────────────────
    Repeater {
        model: (root.stateRef && root.stateRef.activeSmartGuides) ? root.stateRef.activeSmartGuides : []

        delegate: Item {
            required property var modelData

            readonly property bool isVertical: modelData.type === "v"
            readonly property real linePos: modelData.pos
            readonly property real startCoord: modelData.min !== undefined ? (modelData.min - 14) : 0
            readonly property real endCoord: modelData.max !== undefined ? (modelData.max + 14) : (isVertical ? root.screenHeight : root.screenWidth)
            readonly property real spanLength: Math.max(20, endCoord - startCoord)

            x: isVertical ? Math.round(linePos - 0.75 * root.guideScale) : Math.round(startCoord)
            y: isVertical ? Math.round(startCoord) : Math.round(linePos - 0.75 * root.guideScale)
            width: isVertical ? Math.max(0.2, 1.5 * root.guideScale) : Math.round(spanLength)
            height: isVertical ? Math.round(spanLength) : Math.max(0.2, 1.5 * root.guideScale)

            Rectangle {
                anchors.fill: parent
                color: "#f43f5e" // Rosa/magenta magnético característico de Figma
            }

            // Extremos en "T" o punto terminal de guía
            Rectangle {
                visible: isVertical
                x: -2 * root.guideScale
                y: 0
                width: 5 * root.guideScale
                height: 5 * root.guideScale
                radius: 2.5 * root.guideScale
                color: "#f43f5e"
            }
            Rectangle {
                visible: isVertical
                x: -2 * root.guideScale
                y: parent.height - 5 * root.guideScale
                width: 5 * root.guideScale
                height: 5 * root.guideScale
                radius: 2.5 * root.guideScale
                color: "#f43f5e"
            }
            Rectangle {
                visible: !isVertical
                x: 0
                y: -2 * root.guideScale
                width: 5 * root.guideScale
                height: 5 * root.guideScale
                radius: 2.5 * root.guideScale
                color: "#f43f5e"
            }
            Rectangle {
                visible: !isVertical
                x: parent.width - 5 * root.guideScale
                y: -2 * root.guideScale
                width: 5 * root.guideScale
                height: 5 * root.guideScale
                radius: 2.5 * root.guideScale
                color: "#f43f5e"
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 2. MEDICIÓN DE DISTANCIA CON TECLA ALT (ALT + HOVER MEASURE)
    // ─────────────────────────────────────────────────────────────────────────
    Item {
        id: altMeasureContainer
        anchors.fill: parent
        visible: root.stateRef && root.stateRef.altMeasureInfo !== null

        readonly property var info: root.stateRef ? root.stateRef.altMeasureInfo : null

        // Cota horizontal
        Rectangle {
            visible: altMeasureContainer.info && altMeasureContainer.info.hasDistX
            x: altMeasureContainer.info ? altMeasureContainer.info.distX_start : 0
            y: altMeasureContainer.info ? altMeasureContainer.info.distX_y : 0
            width: altMeasureContainer.info ? altMeasureContainer.info.distX_len : 0
            height: Math.max(0.2, 1.5 * root.guideScale)
            color: "#f43f5e"

            Rectangle {
                anchors.centerIn: parent
                height: 18
                implicitWidth: distTxtX.implicitWidth + 10
                radius: 4
                scale: root.guideScale
                transformOrigin: Item.Center
                color: "#f43f5e"

                Text {
                    id: distTxtX
                    anchors.centerIn: parent
                    text: altMeasureContainer.info ? Math.round(altMeasureContainer.info.distX_len) + " px" : ""
                    color: "#ffffff"
                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                }
            }
        }

        // Cota vertical
        Rectangle {
            visible: altMeasureContainer.info && altMeasureContainer.info.hasDistY
            x: altMeasureContainer.info ? altMeasureContainer.info.distY_x : 0
            y: altMeasureContainer.info ? altMeasureContainer.info.distY_start : 0
            width: Math.max(0.2, 1.5 * root.guideScale)
            height: altMeasureContainer.info ? altMeasureContainer.info.distY_len : 0
            color: "#f43f5e"

            Rectangle {
                anchors.centerIn: parent
                height: 18
                implicitWidth: distTxtY.implicitWidth + 10
                radius: 4
                scale: root.guideScale
                transformOrigin: Item.Center
                color: "#f43f5e"

                Text {
                    id: distTxtY
                    anchors.centerIn: parent
                    text: altMeasureContainer.info ? Math.round(altMeasureContainer.info.distY_len) + " px" : ""
                    color: "#ffffff"
                    font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // 3. SPACING LABELS (DISTANCIAS ENTRE ELEMENTOS DURANTE DRAG)
    // ─────────────────────────────────────────────────────────────────────────
    Repeater {
        model: (root.stateRef && root.stateRef.dragSpacingInfo) ? root.stateRef.dragSpacingInfo : []

        delegate: Item {
            required property var modelData

            readonly property bool isHoriz: modelData.axis === "h"
            readonly property real lineStart: modelData.start || 0
            readonly property real lineLen: modelData.length || 0
            readonly property real labelCoord: isHoriz ? (modelData.labelY || 0) : (modelData.labelX || 0)

            visible: lineLen > 0

            // Línea de medición
            Rectangle {
                x: isHoriz ? Math.round(lineStart) : Math.round(labelCoord - 0.75 * root.guideScale)
                y: isHoriz ? Math.round(labelCoord - 0.75 * root.guideScale) : Math.round(lineStart)
                width: isHoriz ? Math.round(lineLen) : Math.max(0.2, 1.5 * root.guideScale)
                height: isHoriz ? Math.max(0.2, 1.5 * root.guideScale) : Math.round(lineLen)
                color: "#f43f5e"

                // T-cap inicio
                Rectangle {
                    x: isHoriz ? 0 : (-3.5 * root.guideScale)
                    y: isHoriz ? (-3.5 * root.guideScale) : 0
                    width: isHoriz ? Math.max(0.2, 1.5 * root.guideScale) : (8 * root.guideScale)
                    height: isHoriz ? (8 * root.guideScale) : Math.max(0.2, 1.5 * root.guideScale)
                    color: "#f43f5e"
                }

                // T-cap fin
                Rectangle {
                    x: isHoriz ? (parent.width - Math.max(0.2, 1.5 * root.guideScale)) : (-3.5 * root.guideScale)
                    y: isHoriz ? (-3.5 * root.guideScale) : (parent.height - Math.max(0.2, 1.5 * root.guideScale))
                    width: isHoriz ? Math.max(0.2, 1.5 * root.guideScale) : (8 * root.guideScale)
                    height: isHoriz ? (8 * root.guideScale) : Math.max(0.2, 1.5 * root.guideScale)
                    color: "#f43f5e"
                }

                // Pill label con el valor en px
                Rectangle {
                    anchors.centerIn: parent
                    height: 18
                    implicitWidth: spacingLabelTxt.implicitWidth + 10
                    radius: 4
                    scale: root.guideScale
                    transformOrigin: Item.Center
                    color: "#f43f5e"
                    visible: lineLen >= 8

                    Text {
                        id: spacingLabelTxt
                        anchors.centerIn: parent
                        text: Math.round(lineLen) + ""
                        color: "#ffffff"
                        font { family: Theme.fontFamily; pixelSize: 9; bold: true }
                    }
                }
            }
        }
    }
}
