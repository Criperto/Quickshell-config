// ThisPCToken.qml — Ícono SVG puro sobre la mesa 2.5D.
// Sin fondos de tarjeta ni textos estáticos. Arrastrable con clic izquierdo dentro del trapecio,
// rotable en 360° con clic derecho sostenido, y tooltip fijable con clic izquierdo.
// Cuenta con perspectiva 2.5D calibrada para apoyarse sobre el plano de la mesa con sombra física.

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import quickshell 1.0
import "../lockscreen/widgets"

Item {
    id: root

    property string tokenIcon: "settings.svg"
    property string tokenTitle: ""
    property string tokenSubtitle: ""
    property var    tokenRows: [] // [{ label, value }]

    // Coordenadas normalizadas sobre la superficie del trapecio (0.0 a 1.0)
    property real normU: 0.5
    property real normV: 0.5
    property real targetRot: 0
    property int  tokenIndex: 0
    property bool tossTrigger: false
    property bool tossFinished: false

    // Referencias a la geometría y límites de la mesa
    property var  deskLeftFn: null
    property var  deskRightFn: null
    property real deskTopY: 0
    property real deskBotY: 0
    property real tokenSize: 60
    property color deskColor: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation * 0.85), Math.min(1, Theme.surface.hsvValue + 0.08), 1.0)

    property bool isHovered: dragArea.containsMouse
    property bool isDragging: dragArea.drag.active
    property bool isRotating: false
    property bool pinned: false

    // Rotación del ícono sobre el plano de la mesa
    property real tokenRotation: 0

    // Estado interno para rotación con clic derecho
    property real _rotStartAngle: 0
    property real _mouseStartAngle: 0

    // Escala natural por profundidad Z (los objetos más al fondo son ligeramente más pequeños)
    readonly property real depthScale: {
        if (!deskTopY || !deskBotY || deskBotY <= deskTopY) return 1.0
        var t = Math.max(0, Math.min(1, (root.y - root.deskTopY) / (root.deskBotY - root.deskTopY)))
        return 0.88 + 0.18 * t
    }

    width: tokenSize
    height: tokenSize

    // Coordenadas calculadas paramétricamente dentro del trapecio
    readonly property real calculatedY: {
        if (!deskTopY || !deskBotY || deskBotY <= deskTopY) return 0
        var minY = deskTopY + Math.max(10, Math.round((deskBotY - deskTopY) * 0.08))
        var maxY = deskBotY - root.height - Math.max(8, Math.round((deskBotY - deskTopY) * 0.06))
        if (maxY < minY) maxY = minY
        return Math.round(minY + Math.max(0, Math.min(1, normV)) * (maxY - minY))
    }

    readonly property real calculatedX: {
        if (!deskLeftFn || !deskRightFn) return 0
        var curY = calculatedY
        var minX = Math.round(deskLeftFn(curY) + 10)
        var maxX = Math.round(deskRightFn(curY) - root.width - 10)
        if (maxX < minX) maxX = minX
        return Math.round(minX + Math.max(0, Math.min(1, normU)) * (maxX - minX))
    }

    // Sincronización instantánea ante redimensionamiento de ventana
    function syncPositionToDesk() {
        if (!tossFinished || isDragging) return
        root.x = calculatedX
        root.y = calculatedY
    }

    onCalculatedXChanged: syncPositionToDesk()
    onCalculatedYChanged: syncPositionToDesk()

    // ESTADO INICIAL OCULTO: Evita flash en (0, 0) antes de la animación
    visible: root.opacity > 0.001
    opacity: 0.0
    x: root.parent ? Math.round((root.parent.width - root.width) / 2) : 200
    y: root.parent ? Math.round(root.parent.height + 60) : 600
    scale: 0.35
    z: (isDragging || isRotating) ? 2000
       : (isHovered ? 1500
       : (pinned ? 1000
       : (10 + Math.round(root.y))))

    // ── Animación de tirada agrupada ("Handful Toss") ───────────────────────
    ParallelAnimation {
        id: tossAnim
        running: false

        SequentialAnimation {
            PauseAnimation {
                // Micro-dispersión simultánea (0 a 35ms), todos salen juntos
                duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive)
                    ? Math.round(Math.abs(Math.sin((root.tokenIndex + 1) * 14.7)) * 35)
                    : 0
            }
            ParallelAnimation {
                NumberAnimation {
                    target: root
                    property: "x"
                    to: root.calculatedX
                    duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 620 : 0
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    target: root
                    property: "y"
                    to: root.calculatedY
                    duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 640 : 0
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.35
                }
                NumberAnimation {
                    target: root
                    property: "scale"
                    from: 0.35
                    to: 1.0
                    duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 600 : 0
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.25
                }
                NumberAnimation {
                    target: root
                    property: "tokenRotation"
                    to: root.targetRot
                    duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 640 : 0
                    easing.type: Easing.OutCubic
                }
                NumberAnimation {
                    target: root
                    property: "opacity"
                    to: 1.0
                    duration: (Theme.animationsEnabled && !GamemodeService.gamemodeActive) ? 240 : 0
                    easing.type: Easing.OutQuad
                }
            }
        }

        onFinished: {
            root.tossFinished = true
            root.syncPositionToDesk()
        }
    }

    onTossTriggerChanged: {
        if (tossTrigger) {
            root.tossFinished = false
            // Origen conjunto: centro inferior del escritorio
            root.x = root.parent ? Math.round((root.parent.width - root.width) / 2) : 200
            root.y = root.parent ? Math.round(root.parent.height + 60) : 600
            root.scale = 0.35
            root.tokenRotation = root.targetRot - 60
            root.opacity = 0.0
            tossAnim.restart()
        }
    }

    // ── Sombra de contacto elíptica en la mesa ──────────────────────────────
    // Ancla visualmente el ícono a la madera/superficie de la mesa
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: -2
        width: parent.width * 0.72
        height: Math.max(5, Math.round(parent.height * 0.16))
        radius: height / 2
        color: Qt.rgba(0, 0, 0, (root.isDragging || root.isRotating) ? 0.20 : 0.42)
        layer.enabled: true
        layer.effect: MultiEffect {
            blurEnabled: true
            blur: 0.65
        }
        scale: (root.isDragging || root.isRotating) ? 0.75 : 1.0
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 120 }
        }
    }

    // ── Contenedor del Ícono SVG con Perspectiva 2.5D Calibrada ──────────────
    Item {
        id: iconHolder
        anchors.fill: parent
        rotation: root.tokenRotation
        transformOrigin: Item.Center

        // Inclinación suave de 18° para apoyarse en el plano sin aplastar groseramente los SVG
        transform: PerspectiveTransform {
            originX: iconHolder.width / 2
            originY: iconHolder.height / 2
            perspX: 0.0
            perspY: 18.0
            focalDistance: 800.0
        }

        // Relleno interior sólido con el color de la mesa (oculta tokens por debajo)
        Image {
            id: iconFillImg
            anchors.fill: parent
            source: root.tokenIcon ? root.tokenIcon.replace(/\.svg$/, "_fill.svg") : ""
            sourceSize: Qt.size(Math.round(parent.width * 2), Math.round(parent.height * 2))
            fillMode: Image.PreserveAspectFit
            visible: status === Image.Ready

            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: root.deskColor
            }

            scale: ((root.isDragging || root.isRotating) ? 1.15 : (root.isHovered ? 1.08 : 1.0)) * root.depthScale
            Behavior on scale {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 120; easing.type: Easing.OutQuad }
            }
        }

        // Líneas SVG del ícono en primer plano
        Image {
            id: iconImg
            anchors.fill: parent
            source: root.tokenIcon
            sourceSize: Qt.size(Math.round(parent.width * 2), Math.round(parent.height * 2))
            fillMode: Image.PreserveAspectFit

            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1
                colorizationColor: (root.isHovered || root.pinned || root.isDragging || root.isRotating)
                    ? Theme.accent
                    : Theme.text

                shadowEnabled: true
                shadowBlur: (root.isDragging || root.isRotating) ? 0.75 : (root.isHovered ? 0.55 : 0.35)
                shadowVerticalOffset: (root.isDragging || root.isRotating) ? 6 : 2
                shadowHorizontalOffset: 0
                shadowColor: Qt.rgba(0, 0, 0, (root.isDragging || root.isRotating) ? 0.6 : 0.35)
            }

            scale: ((root.isDragging || root.isRotating) ? 1.15 : (root.isHovered ? 1.08 : 1.0)) * root.depthScale
            Behavior on scale {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 120; easing.type: Easing.OutQuad }
            }
        }

        // Indicador sutil de fijado (pin) en la esquina del ícono
        Rectangle {
            visible: root.pinned
            anchors.top: parent.top
            anchors.right: parent.right
            width: 8
            height: 8
            radius: 4
            color: Theme.accent
            border.color: Theme.surface
            border.width: 1
        }
    }

    // ── Área interactiva: Clic Izquierdo (Mover/Pin) y Clic Derecho (Rotar) ─
    MouseArea {
        id: dragArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton

        cursorShape: root.isRotating
            ? Qt.SizeAllCursor
            : (drag.active ? Qt.ClosedHandCursor : Qt.PointingHandCursor)

        drag.target: (pressedButtons & Qt.LeftButton) ? root : null
        drag.axis: Drag.XAndYAxis
        drag.minimumY: {
            if (!root.deskTopY || !root.deskBotY || root.deskBotY <= root.deskTopY) return 10
            return Math.round(root.deskTopY + Math.max(10, (root.deskBotY - root.deskTopY) * 0.08))
        }
        drag.maximumY: {
            if (!root.deskTopY || !root.deskBotY || root.deskBotY <= root.deskTopY) return (root.parent ? root.parent.height - root.height - 10 : 800)
            return Math.round(root.deskBotY - root.height - Math.max(8, (root.deskBotY - root.deskTopY) * 0.06))
        }
        drag.minimumX: root.deskLeftFn ? Math.round(root.deskLeftFn(root.y) + 10) : 10
        drag.maximumX: root.deskRightFn ? Math.round(root.deskRightFn(root.y) - root.width - 10) : (root.parent ? root.parent.width - root.width - 10 : 800)

        onPressed: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                root.isRotating = true
                root._rotStartAngle = root.tokenRotation
                var cx = root.width / 2
                var cy = root.height / 2
                root._mouseStartAngle = Math.atan2(mouse.y - cy, mouse.x - cx) * 180 / Math.PI
            }
        }

        onPositionChanged: (mouse) => {
            if (root.isRotating && (mouse.buttons & Qt.RightButton)) {
                var cx = root.width / 2
                var cy = root.height / 2
                var curAngle = Math.atan2(mouse.y - cy, mouse.x - cx) * 180 / Math.PI
                var delta = curAngle - root._mouseStartAngle
                root.tokenRotation = Math.round(root._rotStartAngle + delta)
            } else if (drag.active) {
                // Confinamiento estricto en tiempo real dentro del trapecio
                if (root.deskLeftFn && root.deskRightFn) {
                    var minX = Math.round(root.deskLeftFn(root.y) + 10)
                    var maxX = Math.round(root.deskRightFn(root.y) - root.width - 10)
                    if (root.x < minX) root.x = minX
                    else if (root.x > maxX) root.x = maxX
                }
            }
        }

        onReleased: (mouse) => {
            if (mouse.button === Qt.RightButton) {
                root.isRotating = false
            } else if (mouse.button === Qt.LeftButton) {
                // Actualizar normU y normV relativas a la superficie al soltar
                if (root.deskTopY && root.deskBotY && root.deskBotY > root.deskTopY) {
                    var minY = root.deskTopY + Math.max(10, Math.round((root.deskBotY - root.deskTopY) * 0.08))
                    var maxY = root.deskBotY - root.height - Math.max(8, Math.round((root.deskBotY - root.deskTopY) * 0.06))
                    if (maxY > minY) {
                        root.normV = Math.max(0.02, Math.min(0.98, (root.y - minY) / (maxY - minY)))
                    }
                }
                if (root.deskLeftFn && root.deskRightFn) {
                    var curMinX = Math.round(root.deskLeftFn(root.y) + 10)
                    var curMaxX = Math.round(root.deskRightFn(root.y) - root.width - 10)
                    if (curMaxX > curMinX) {
                        root.normU = Math.max(0.02, Math.min(0.98, (root.x - curMinX) / (curMaxX - curMinX)))
                    }
                }
            }
        }

        onClicked: (mouse) => {
            if (mouse.button === Qt.LeftButton) {
                root.pinned = !root.pinned
            }
        }
    }

    // ── Tooltip Flotante de Especificaciones ────────────────────────────────
    // Presentación vertical nítida (billboard), con clamp horizontal y auto-flip vertical
    Item {
        id: tooltipContainer
        visible: (root.isHovered || root.pinned) && !root.isDragging && !root.isRotating
        z: 300

        width: Math.max(200, specCol.implicitWidth + 20)
        height: specCol.implicitHeight + 18

        // Clamping horizontal estricto dentro del ancho visible del escritorio
        x: {
            var ideal = (root.width - width) / 2
            if (!root.parent) return ideal
            var absX = root.x + ideal
            var minX = 10
            var maxX = root.parent.width - width - 10
            if (absX < minX) return minX - root.x
            if (absX > maxX) return maxX - root.x
            return ideal
        }

        // Auto-flip vertical y clamp absoluto para no salirse jamás del contenedor
        readonly property bool showBelow: {
            var spaceBelow = (root.parent ? root.parent.height : 600) - (root.y + root.height)
            var spaceAbove = root.y - (root.deskTopY > 0 ? root.deskTopY : 20)
            if (spaceBelow >= height + 14) return true
            if (spaceAbove >= height + 14) return false
            return spaceBelow >= spaceAbove
        }

        y: {
            var idealY = showBelow ? (root.height + 8) : (-height - 8)
            var absY = root.y + idealY
            if (absY < 6) return 6 - root.y
            if (root.parent && absY + height > root.parent.height - 6) {
                return (root.parent.height - 6 - height) - root.y
            }
            return idealY
        }
        transformOrigin: showBelow ? Item.Top : Item.Bottom

        opacity: visible ? 1.0 : 0.0
        scale: visible ? 1.0 : 0.94
        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 140 }
        }
        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 140; easing.type: Easing.OutQuad }
        }

        Rectangle {
            anchors.fill: parent
            radius: 10
            color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.08), 1.0)
            border.color: root.pinned
                ? Theme.accent
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.20)
            border.width: root.pinned ? 1.5 : 1

            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: Qt.rgba(0, 0, 0, 0.5)
                shadowBlur: 0.6
                shadowVerticalOffset: 4
            }

            ColumnLayout {
                id: specCol
                anchors.fill: parent
                anchors.margins: 10
                spacing: 5

                // Cabecera del Tooltip
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: root.tokenTitle
                        color: Theme.accent
                        font {
                            pixelSize: 11
                            bold: true
                            family: Theme.fontFamilyDisplay
                        }
                        elide: Text.ElideRight
                    }

                    Text {
                        text: root.pinned ? I18n.t("config.about.pinned", "Fijado") : I18n.t("config.about.click_to_pin", "Clic fija")
                        color: Theme.muted
                        font {
                            pixelSize: 9
                            family: Theme.fontFamily
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                }

                // Filas de Especificaciones
                Repeater {
                    model: root.tokenRows

                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.preferredWidth: 105
                            text: modelData.label || ""
                            color: Theme.muted
                            elide: Text.ElideRight
                            font {
                                pixelSize: 10
                                family: Theme.fontFamily
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: modelData.value || "—"
                            color: Theme.text
                            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                            font {
                                pixelSize: 10
                                family: Theme.fontFamilyMonospace
                            }
                        }
                    }
                }
            }
        }
    }
}
