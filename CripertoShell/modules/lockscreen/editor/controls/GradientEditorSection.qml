import QtQuick
import QtQuick.Layouts
import CripertoShell 1.0
import "."
import "../.."
import "../../widgets"

ColumnLayout {
    id: root

    required property var stateRef
    property string targetProperty: "gradient" // "gradient" | "strokeGradient"
    property string sectionTitle: targetProperty === "strokeGradient" ? "Relleno de Borde / Degradado" : "Tipo de Color / Degradado"

    readonly property string targetName: root.targetProperty === "strokeGradient" ? "stroke" : "fill"
    readonly property var rawGrad: root.stateRef
        ? (root.targetProperty === "strokeGradient" ? root.stateRef.strokeGradient : root.stateRef.gradient)
        : null
    readonly property bool gradEnabled: Boolean(root.rawGrad && root.rawGrad.enabled)
    readonly property string gradType: (root.rawGrad && root.rawGrad.type) ? root.rawGrad.type : "linear"
    readonly property var gradStops: (root.rawGrad && LockGradientUtils.isArrayLike(root.rawGrad.stops)) ? root.rawGrad.stops : []
    readonly property int selStopIdx: {
        var idx = root.stateRef ? root.stateRef.selectedGradientStopIndex : 0
        return Math.max(0, Math.min(Math.max(0, gradStops.length - 1), idx))
    }
    readonly property var activeStop: (gradStops.length > selStopIdx) ? gradStops[selStopIdx] : null
    readonly property bool isTargetFocused: root.stateRef && root.stateRef.activeGradientTarget === root.targetName
    readonly property real targetContentW: {
        if (!root.stateRef) return 200
        var sel = root.stateRef.selectedObject
        return Math.max(10, (sel && sel.activeContentWidth > 0) ? sel.activeContentWidth : root.stateRef.baseWidth)
    }
    readonly property real targetContentH: {
        if (!root.stateRef) return 200
        var sel = root.stateRef.selectedObject
        return Math.max(10, (sel && sel.activeContentHeight > 0) ? sel.activeContentHeight : root.stateRef.baseHeight)
    }

    onVisibleChanged: {
        if (!root.stateRef) return
        if (visible && root.gradEnabled) {
            if (!root.stateRef.gradientInspectorOpen) root.stateRef.gradientInspectorOpen = true
        } else if (!visible && root.stateRef.activeGradientTarget === root.targetName && root.stateRef.gradientInspectorOpen) {
            root.stateRef.gradientInspectorOpen = false
        }
    }

    function commitGrad(nextGrad, immediate) {
        if (!root.stateRef) return
        var clean = LockGradientUtils.clone(
            nextGrad,
            "accent",
            root.targetProperty === "strokeGradient" ? "text" : "color4"
        )
        root.stateRef.activeGradientTarget = root.targetName
        root.stateRef.gradientInspectorOpen = true
        if (root.targetProperty === "strokeGradient") {
            root.stateRef.strokeGradient = clean
        } else {
            root.stateRef.gradient = clean
        }
        if (immediate) {
            root.stateRef.syncToSelectedObject(true)
            root.stateRef.pushHistorySnapshotDebounced("Editar Degradado")
        }
    }

    function setGradEnabled(en) {
        var g = LockGradientUtils.clone(
            root.rawGrad,
            "accent",
            root.targetProperty === "strokeGradient" ? "text" : "color4"
        )
        g.enabled = Boolean(en)
        if (root.stateRef) {
            root.stateRef.activeGradientTarget = root.targetName
            root.stateRef.gradientInspectorOpen = Boolean(en)
        }
        commitGrad(g, true)
    }

    function updateStop(idx, mutatorFn, immediate) {
        var g = LockGradientUtils.clone(root.rawGrad)
        if (idx < 0 || idx >= g.stops.length) return
        mutatorFn(g.stops[idx])
        if (idx < g.stops.length && g.stops.length > 1) {
            var targetRef = g.stops[idx]
            g.stops.sort(function(a, b) { return a.pos - b.pos })
            var newIdx = g.stops.indexOf(targetRef)
            if (newIdx !== -1 && root.stateRef) {
                root.stateRef.selectedGradientStopIndex = newIdx
            }
        }
        commitGrad(g, Boolean(immediate))
    }

    Layout.fillWidth: true
    spacing: 8

    // Selector Sólido vs Degradado
    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Rectangle {
            Layout.fillWidth: true
            height: 26
            radius: 6
            color: !root.gradEnabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
            border.color: !root.gradEnabled ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
            border.width: 1
            Text {
                anchors.centerIn: parent
                text: I18n.t("lockscreen.editor.grad.solid", "Solid")
                color: !root.gradEnabled ? Theme.accent : Theme.text
                font { family: Theme.fontFamily; pixelSize: 10; bold: !root.gradEnabled }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.setGradEnabled(false)
            }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 26
            radius: 6
            color: root.gradEnabled ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
            border.color: root.gradEnabled ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
            border.width: 1
            Text {
                anchors.centerIn: parent
                text: I18n.t("lockscreen.editor.grad.gradient", "Gradient")
                color: root.gradEnabled ? Theme.accent : Theme.text
                font { family: Theme.fontFamily; pixelSize: 10; bold: root.gradEnabled }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.setGradEnabled(true)
            }
        }
    }

    // Contenido Completo del Editor de Degradados
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 8
        visible: root.gradEnabled

        // Fila de Tipo Figma + Foco Gizmo
        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            Repeater {
                model: [
                    { id: "linear",  label: I18n.t("lockscreen.editor.grad.linear", "Linear") },
                    { id: "radial",  label: I18n.t("lockscreen.editor.grad.radial", "Radial") },
                    { id: "angular", label: I18n.t("lockscreen.editor.grad.angular", "Angular") },
                    { id: "diamond", label: I18n.t("lockscreen.editor.grad.diamond", "Diamond") }
                ]
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isSel: root.gradType === modelData.id
                    Layout.fillWidth: true
                    height: 24
                    radius: 5
                    color: isSel ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                    border.color: isSel ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: modelData.label
                        color: parent.isSel ? Theme.accent : Theme.text
                        font { family: Theme.fontFamily; pixelSize: 9; bold: parent.isSel }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var g = LockGradientUtils.clone(root.rawGrad)
                            var prevType = g.type
                            g.type = modelData.id
                            if (modelData.id !== "linear" && prevType === "linear") {
                                g.p0x = 0.5; g.p0y = 0.5
                                g.p1x = 0.95; g.p1y = 0.5
                                var perp = LockGradientUtils.computePerpendicularP2(g.p0x, g.p0y, g.p1x, g.p1y, root.targetContentW, root.targetContentH)
                                g.p2x = perp.x; g.p2y = perp.y
                            } else if (modelData.id === "linear" && prevType !== "linear") {
                                g.p0x = 0.5; g.p0y = 0.0
                                g.p1x = 0.5; g.p1y = 1.0
                                g.p2x = 1.0; g.p2y = 0.0
                            }
                            root.commitGrad(g, true)
                        }
                    }
                }
            }
        }

        // Barra de Gizmo en Lienzo + Visibilidad + Invertir + Rotar 90°
        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            Rectangle {
                Layout.fillWidth: true
                height: 22
                radius: 5
                color: root.isTargetFocused ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                border.color: root.isTargetFocused ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1
                Text {
                    anchors.centerIn: parent
                    text: root.isTargetFocused ? ("Gizmo: " + (root.targetName === "stroke" ? "Borde" : "Relleno")) : "Ajustar en Lienzo"
                    color: root.isTargetFocused ? Theme.accent : Theme.text
                    font { family: Theme.fontFamily; pixelSize: 9; bold: root.isTargetFocused }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (root.stateRef) {
                            root.stateRef.activeGradientTarget = root.targetName
                            root.stateRef.gradientInspectorOpen = true
                            root.stateRef.gradientGizmoVisible = true
                        }
                    }
                }
            }

            Rectangle {
                id: gizmoVisBtn
                readonly property bool gizmoOn: Boolean(root.stateRef && root.stateRef.gradientGizmoVisible)
                width: 48; height: 22; radius: 5
                color: gizmoOn ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.16) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                border.color: gizmoOn ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1
                Text {
                    anchors.centerIn: parent
                    text: gizmoVisBtn.gizmoOn ? "👁 Ver" : "Oculto"
                    color: gizmoVisBtn.gizmoOn ? Theme.accent : Theme.muted
                    font { family: Theme.fontFamily; pixelSize: 9 }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.stateRef) root.stateRef.gradientGizmoVisible = !root.stateRef.gradientGizmoVisible
                }
            }

            Rectangle {
                width: 56; height: 22; radius: 5
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1
                Text { anchors.centerIn: parent; text: "⇄ Invertir"; color: Theme.text; font { family: Theme.fontFamily; pixelSize: 9 } }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.commitGrad(LockGradientUtils.reverseStops(root.rawGrad), true)
                }
            }

            Rectangle {
                width: 46; height: 22; radius: 5
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1
                Text { anchors.centerIn: parent; text: "↻ 90°"; color: Theme.text; font { family: Theme.fontFamily; pixelSize: 9 } }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.commitGrad(LockGradientUtils.rotate90(root.rawGrad, root.targetContentW, root.targetContentH), true)
                }
            }
        }

        // Copiar / Pegar Degradado + Presets Rápidos de 1 Clic
        RowLayout {
            Layout.fillWidth: true
            spacing: 4

            Rectangle {
                width: 54; height: 20; radius: 5
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                border.width: 1
                Text { anchors.centerIn: parent; text: I18n.t("lockscreen.editor.grad.copy", "Copy"); color: Theme.text; font { family: Theme.fontFamily; pixelSize: 9 } }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: if (root.stateRef) root.stateRef.copyGradient(root.targetName)
                }
            }

            Rectangle {
                id: pasteGradBtn
                readonly property bool canPaste: Boolean(root.stateRef && root.stateRef.copiedGradient)
                width: 52; height: 20; radius: 5
                opacity: canPaste ? 1.0 : 0.40
                color: canPaste ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                border.color: canPaste ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                border.width: 1
                Text { anchors.centerIn: parent; text: I18n.t("lockscreen.editor.grad.paste", "Paste"); color: pasteGradBtn.canPaste ? Theme.accent : Theme.muted; font { family: Theme.fontFamily; pixelSize: 9 } }
                MouseArea {
                    anchors.fill: parent
                    enabled: pasteGradBtn.canPaste
                    cursorShape: pasteGradBtn.canPaste ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: if (root.stateRef) root.stateRef.pasteGradient(root.targetName)
                }
            }

            Repeater {
                model: [
                    { label: I18n.t("lockscreen.editor.grad.theme_preset", "Theme"), stops: [
                        { pos: 0.0, isCustom: false, colorChoice: "accent", hex: "#ffffff", alpha: 1.0 },
                        { pos: 1.0, isCustom: false, colorChoice: "color4", hex: "#ffffff", alpha: 1.0 }
                    ]},
                    { label: "100→0%", stops: [
                        { pos: 0.0, isCustom: false, colorChoice: "text", hex: "#ffffff", alpha: 1.0 },
                        { pos: 1.0, isCustom: false, colorChoice: "text", hex: "#ffffff", alpha: 0.0 }
                    ]},
                    { label: I18n.t("lockscreen.editor.grad.sunset_preset", "Sunset"), stops: [
                        { pos: 0.0, isCustom: true, colorChoice: "accent", hex: "#ff6b6b", alpha: 1.0 },
                        { pos: 0.5, isCustom: true, colorChoice: "accent", hex: "#feca57", alpha: 1.0 },
                        { pos: 1.0, isCustom: true, colorChoice: "accent", hex: "#5f27cd", alpha: 1.0 }
                    ]},
                    { label: I18n.t("lockscreen.editor.grad.glass_preset", "Crystal"), stops: [
                        { pos: 0.0,  isCustom: false, colorChoice: "white", hex: "#ffffff", alpha: 0.75 },
                        { pos: 0.55, isCustom: false, colorChoice: "white", hex: "#ffffff", alpha: 0.15 },
                        { pos: 1.0,  isCustom: false, colorChoice: "white", hex: "#ffffff", alpha: 0.45 }
                    ]}
                ]
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true
                    height: 20
                    radius: 5
                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                    border.width: 1
                    Text {
                        anchors.centerIn: parent
                        text: modelData.label
                        color: Theme.text
                        font { family: Theme.fontFamily; pixelSize: 9 }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            var g = LockGradientUtils.clone(root.rawGrad)
                            g.enabled = true
                            g.stops = modelData.stops.map(function(st) { return Object.assign({}, st) })
                            if (root.stateRef) root.stateRef.selectedGradientStopIndex = 0
                            root.commitGrad(g, true)
                        }
                    }
                }
            }
        }

        // Barra Interactiva de Stops (estilo Figma con damero de transparencia)
        Item {
            id: stopBarWrapper
            Layout.fillWidth: true
            height: 30

            CheckerboardCanvas {
                id: checkerCanvas
                x: 6; y: 4
                width: Math.max(20, stopBarWrapper.width - 12)
                height: 18
                cellSize: 6
                lightColor: "#4a4a52"
                darkColor: "#2e2e34"
                clearBeforePaint: true
            }

            // Previsualización lineal horizontal de los stops actuales
            LockGradientFill {
                id: stopsPreviewBar
                x: 6; y: 4
                width: Math.max(20, stopBarWrapper.width - 12)
                height: 18
                gradientData: {
                    var g = LockGradientUtils.clone(root.rawGrad)
                    g.enabled = true
                    g.type = "linear"
                    g.p0x = 0.0; g.p0y = 0.5
                    g.p1x = 1.0; g.p1y = 0.5
                    g.p2x = 0.0; g.p2y = 1.0
                    return g
                }
            }

            Rectangle {
                x: 6; y: 4
                width: Math.max(20, stopBarWrapper.width - 12)
                height: 18
                radius: 4
                color: "transparent"
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.22)
                border.width: 1
            }

            // Clic en zona vacía de la barra agrega un nuevo stop (hasta 8)
            MouseArea {
                x: 6; y: 4
                width: Math.max(20, stopBarWrapper.width - 12)
                height: 18
                cursorShape: Qt.PointingHandCursor
                onClicked: mouse => {
                    var g = LockGradientUtils.clone(root.rawGrad)
                    if (g.stops.length >= 8) return
                    var pos = Math.max(0.0, Math.min(1.0, mouse.x / Math.max(1, width)))
                    pos = Math.round(pos * 100) / 100
                    var baseStop = root.activeStop || g.stops[0]
                    var newStop = {
                        pos: pos,
                        colorChoice: baseStop ? baseStop.colorChoice : "accent",
                        isCustom: true,
                        hex: baseStop ? LockGradientUtils.stopHexDisplay(baseStop) : "#ffffff",
                        alpha: baseStop ? baseStop.alpha : 1.0
                    }
                    g.stops.push(newStop)
                    g.stops.sort(function(a, b) { return a.pos - b.pos })
                    var newIdx = g.stops.indexOf(newStop)
                    if (root.stateRef && newIdx !== -1) root.stateRef.selectedGradientStopIndex = newIdx
                    root.commitGrad(g, true)
                }
            }

            // Marcadores arrastrables para cada Stop
            Repeater {
                model: root.gradStops
                delegate: Item {
                    id: stopHandle
                    required property var modelData
                    required property int index
                    readonly property bool isSel: index === root.selStopIdx
                    readonly property color stopColor: LockGradientUtils.resolveStopColor(modelData)

                    x: 6 + modelData.pos * Math.max(20, stopBarWrapper.width - 12) - 6
                    y: 2
                    width: 12
                    height: 24
                    z: isSel ? 5 : 2

                    Rectangle {
                        anchors.fill: parent
                        radius: 4
                        color: stopHandle.stopColor
                        border.color: stopHandle.isSel ? Theme.accent : "#ffffff"
                        border.width: stopHandle.isSel ? 2.5 : 1.5
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.SizeHorCursor
                        preventStealing: true
                        onPressed: {
                            if (root.stateRef) {
                                root.stateRef.activeGradientTarget = root.targetName
                                root.stateRef.selectedGradientStopIndex = stopHandle.index
                                root.stateRef.gradientInspectorOpen = true
                                root.stateRef.beginTransaction("Mover Stop de Degradado")
                            }
                        }
                        onPositionChanged: mouse => {
                            if (!pressed) return
                            var p = mapToItem(stopsPreviewBar, mouse.x, mouse.y)
                            var newPos = Math.max(0.0, Math.min(1.0, p.x / Math.max(1, stopsPreviewBar.width)))
                            newPos = Math.round(newPos * 100) / 100
                            root.updateStop(stopHandle.index, function(s) { s.pos = newPos }, false)
                        }
                        onReleased: {
                            root.commitGrad(root.rawGrad, true)
                            if (root.stateRef) root.stateRef.endTransaction()
                        }
                        onCanceled: {
                            if (root.stateRef) root.stateRef.cancelTransaction()
                        }
                    }
                }
            }
        }

        // Header del Stop Activo + botón Agregar/Quitar
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: I18n.t("lockscreen.editor.grad.stop_label", "Stop #%1").replace("%1", root.selStopIdx + 1) + " / " + root.gradStops.length
                color: Theme.text
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
                Layout.fillWidth: true
            }

            Rectangle {
                visible: root.gradStops.length < 8
                width: 24; height: 22; radius: 5
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.16)
                border.color: Theme.accent
                border.width: 1
                Text { anchors.centerIn: parent; text: "+"; color: Theme.accent; font { family: Theme.fontFamily; pixelSize: 12; bold: true } }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var g = LockGradientUtils.clone(root.rawGrad)
                        if (g.stops.length >= 8) return
                        var curS = root.activeStop || g.stops[0]
                        var newStop = {
                            pos: Math.min(1.0, Math.max(0.0, curS.pos < 0.9 ? curS.pos + 0.1 : 0.5)),
                            colorChoice: curS.colorChoice,
                            isCustom: curS.isCustom,
                            hex: curS.hex,
                            alpha: curS.alpha
                        }
                        g.stops.push(newStop)
                        g.stops.sort(function(a, b) { return a.pos - b.pos })
                        var ni = g.stops.indexOf(newStop)
                        if (root.stateRef && ni !== -1) root.stateRef.selectedGradientStopIndex = ni
                        root.commitGrad(g, true)
                    }
                }
            }

            Rectangle {
                visible: root.gradStops.length > 2
                width: 24; height: 22; radius: 5
                color: Qt.hsva(Theme.danger.hsvHue, Theme.danger.hsvSaturation, Theme.danger.hsvValue, 0.16)
                border.color: Theme.danger
                border.width: 1
                Text { anchors.centerIn: parent; text: "−"; color: Theme.danger; font { family: Theme.fontFamily; pixelSize: 12; bold: true } }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        var g = LockGradientUtils.clone(root.rawGrad)
                        if (g.stops.length <= 2) return
                        g.stops.splice(root.selStopIdx, 1)
                        if (root.stateRef) root.stateRef.selectedGradientStopIndex = Math.max(0, root.selStopIdx - 1)
                        root.commitGrad(g, true)
                    }
                }
            }
        }

        // Posición y Opacidad del Stop Activo
        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.grad.stop_pos", "Stop Position")
            value: root.activeStop ? Math.round(root.activeStop.pos * 100) : 0
            from: 0; to: 100; stepSize: 1; suffix: "%"
            onValueModified: val => {
                root.updateStop(root.selStopIdx, function(s) { s.pos = Math.max(0, Math.min(1, val / 100.0)) }, true)
            }
        }

        KitchenSinkSlider {
            label: I18n.t("lockscreen.editor.grad.stop_op", "Stop Opacity")
            value: root.activeStop ? Math.round(root.activeStop.alpha * 100) : 100
            from: 0; to: 100; stepSize: 1; suffix: "%"
            onValueModified: val => {
                root.updateStop(root.selStopIdx, function(s) { s.alpha = Math.max(0, Math.min(1, val / 100.0)) }, true)
            }
        }

        // Campo HEX manual del Stop Activo
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                width: 24; height: 24; radius: 6
                color: root.activeStop ? LockGradientUtils.resolveStopColor(root.activeStop) : "#ffffff"
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.25)
                border.width: 1
            }

            Text {
                text: "HEX"
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: 10; bold: true }
            }

            Rule9TextInput {
                Layout.fillWidth: true
                height: 24
                text: root.activeStop ? LockGradientUtils.stopHexDisplay(root.activeStop) : "#ffffff"
                placeholder: "#RRGGBB"
                onTextModified: newHex => {
                    var clean = (newHex || "").trim()
                    if (clean === "") return
                    if (clean.charAt(0) !== "#") clean = "#" + clean
                    if (/^#[0-9A-Fa-f]{6}$/.test(clean) || /^#[0-9A-Fa-f]{8}$/.test(clean)) {
                        root.updateStop(root.selStopIdx, function(s) {
                            s.isCustom = true
                            s.hex = clean.toLowerCase()
                        }, true)
                    }
                }
            }
        }

        // Paleta Semántica Theme.* / Pywal para el Stop Activo
        Flow {
            Layout.fillWidth: true
            spacing: 6

            readonly property var stopPalette: [
                { key: "accent",     col: Theme.accent },
                { key: "text",       col: Theme.text },
                { key: "color1",     col: Theme.color1 },
                { key: "color2",     col: Theme.color2 },
                { key: "color3",     col: Theme.color3 },
                { key: "color4",     col: Theme.color4 },
                { key: "color5",     col: Theme.color5 },
                { key: "color6",     col: Theme.color6 },
                { key: "color7",     col: Theme.color7 },
                { key: "color8",     col: Theme.color8 },
                { key: "color9",     col: Theme.color9 },
                { key: "color10",    col: Theme.color10 },
                { key: "color11",    col: Theme.color11 },
                { key: "color12",    col: Theme.color12 },
                { key: "color13",    col: Theme.color13 },
                { key: "color14",    col: Theme.color14 },
                { key: "color15",    col: Theme.color15 },
                { key: "surface",    col: Theme.surface },
                { key: "background", col: Theme.background },
                { key: "white",      col: "#ffffff" },
                { key: "black",      col: "#000000" }
            ]

            Repeater {
                model: parent.stopPalette
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isSel: Boolean(root.activeStop && !root.activeStop.isCustom && root.activeStop.colorChoice === modelData.key)
                    width: 22; height: 22; radius: 11
                    color: modelData.col
                    border.color: isSel ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.20)
                    border.width: isSel ? 2.5 : 1

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.updateStop(root.selStopIdx, function(s) {
                                s.isCustom = false
                                s.colorChoice = modelData.key
                            }, true)
                        }
                    }
                }
            }
        }
    }
}
