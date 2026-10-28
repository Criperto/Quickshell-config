import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Shapes
import QtQuick.Controls
import quickshell 1.0
import "."
import "MermaidParser.js" as MermaidParser
import "MermaidShapes.js" as MermaidShapes
import "MermaidLayout.js" as MermaidLayout

Item {
    id: root

    property string source: ""
    property real availableWidth: parent ? parent.width : 500
    property bool liveEditMode: false

    readonly property bool parseOk: !!(layoutResult && layoutResult.ok)
    readonly property string errorMessage: (layoutResult && layoutResult.error) ? layoutResult.error.msg : ""
    readonly property bool isUnsupported: !!(layoutResult && layoutResult.unsupported)

    property var layoutResult: null

    readonly property real zoomK: (typeof EditorMetrics !== "undefined" && EditorMetrics.zoom) ? EditorMetrics.zoom : 1.0
    readonly property real naturalW: (layoutResult && typeof layoutResult.width === "number") ? layoutResult.width : 200
    readonly property real naturalH: (layoutResult && typeof layoutResult.height === "number") ? layoutResult.height : 80
    readonly property real renderScale: {
        var avail = availableWidth - 28;
        if (avail > 0 && naturalW * zoomK > avail) {
            return Math.max(avail / naturalW, zoomK * 0.65);
        }
        return zoomK;
    }

    implicitWidth: availableWidth
    implicitHeight: {
        if (!layoutResult) return 80;
        if (!layoutResult.ok) return Math.max(80, errorBanner.implicitHeight + 20);
        return Math.max(90, Math.round(naturalH * renderScale) + 24);
    }

    // TextMetrics para medición exacta de texto en espacio de diseño (base 1.0)
    TextMetrics {
        id: nodeTextMetrics
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeBody - 1
    }

    TextMetrics {
        id: edgeTextMetrics
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeCaption
    }

    function measureText(text, fontPx) {
        if (fontPx <= 12) {
            edgeTextMetrics.text = text || "";
            return {
                width: Math.max(16, Math.ceil(edgeTextMetrics.advanceWidth)),
                height: Math.max(14, Math.ceil(edgeTextMetrics.height * 1.25))
            };
        } else {
            nodeTextMetrics.text = text || "";
            return {
                width: Math.max(24, Math.ceil(nodeTextMetrics.advanceWidth)),
                height: Math.max(18, Math.ceil(nodeTextMetrics.height * 1.3))
            };
        }
    }

    function pieSliceColor(idx) {
        var palette = [
            Theme.color4,
            Theme.color2,
            Theme.color3,
            Theme.color5,
            Theme.color6,
            Theme.color1,
            Theme.color12,
            Theme.color10,
            Theme.color11,
            Theme.color13,
            Theme.color14
        ];
        return palette[idx % palette.length];
    }

    Timer {
        id: updateDebounce
        interval: 160
        repeat: false
        onTriggered: root._recomputeLayout()
    }

    onSourceChanged: {
        if (root.liveEditMode) {
            updateDebounce.restart();
        } else {
            root._recomputeLayout();
        }
    }

    Component.onCompleted: root._recomputeLayout()

    function _recomputeLayout() {
        if (!source || source.trim() === "") {
            layoutResult = { ok: true, empty: true, width: 200, height: 60 };
            return;
        }

        var parsed = MermaidParser.parse(source);
        if (!parsed.ok) {
            layoutResult = parsed;
            return;
        }

        var res = MermaidLayout.layout(parsed, root.measureText, {
            maxWidth: 800,
            fontSize: Theme.fontSizeBody - 1
        });
        layoutResult = res;
    }

    // ── VISTA DE ERROR O NO SOPORTADO ────────────────────────────────────────
    Rectangle {
        id: errorBanner
        implicitWidth: Math.min(parent.width - 24, 460)
        implicitHeight: errCol.implicitHeight + 24
        width: implicitWidth
        height: implicitHeight
        anchors.centerIn: parent
        visible: !root.parseOk && !(root.layoutResult && root.layoutResult.empty)
        radius: 8
        color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.12)
        border.color: Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.35)
        border.width: 1

        ColumnLayout {
            id: errCol
            anchors.centerIn: parent
            width: parent.width - 24
            spacing: 6

            RowLayout {
                spacing: 8
                Image {
                    width: 16; height: 16
                    source: Theme.iconsPath + (root.isUnsupported ? "info.svg" : "alert.svg")
                    sourceSize: Qt.size(16, 16)
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: root.isUnsupported ? Theme.accent : Theme.danger
                    }
                }
                Text {
                    text: root.isUnsupported
                        ? I18n.t("notes.mermaid.unsupported", "Diagrama en desarrollo para próximas fases")
                        : I18n.t("notes.mermaid.syntax_error", "Error de sintaxis en diagrama Mermaid")
                    color: root.isUnsupported ? Theme.accent : Theme.danger
                    font.family: Theme.fontFamily
                    font.pixelSize: EditorMetrics.fs(Theme.fontSizeBody - 1)
                    font.bold: true
                }
            }

            Text {
                text: root.errorMessage
                color: Theme.text
                font.family: Theme.fontFamilyMonospace || "monospace"
                font.pixelSize: EditorMetrics.fs(Theme.fontSizeCaption)
                wrapMode: Text.Wrap
                Layout.fillWidth: true
            }
        }
    }

    // ── VISTA PRINCIPAL DEL DIAGRAMA CON SCROLL HORIZONTAL SI DESBORDA ───────
    Flickable {
        id: diagramFlickable
        anchors.fill: parent
        anchors.margins: 6
        visible: root.parseOk && !(root.layoutResult && root.layoutResult.empty)
        clip: true
        flickableDirection: Flickable.HorizontalFlick
        contentWidth: Math.max(width, Math.round(root.naturalW * root.renderScale) + 24)
        contentHeight: Math.max(height, Math.round(root.naturalH * root.renderScale) + 12)

        ScrollBar.horizontal: CustomScrollBar {}

        Item {
            id: diagramContent
            width: Math.round(root.naturalW * root.renderScale)
            height: Math.round(root.naturalH * root.renderScale)
            x: Math.max(12, Math.round((diagramFlickable.width - width) / 2))
            y: 6

            Item {
                id: scaledCanvas
                width: root.naturalW
                height: root.naturalH
                scale: root.renderScale
                transformOrigin: Item.TopLeft

                // ── Título del diagrama ──
                Text {
                    id: diagramTitle
                    visible: !!(root.layoutResult && root.layoutResult.title)
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: (root.layoutResult && root.layoutResult.title) ? root.layoutResult.title : ""
                    color: Theme.text
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeBody + 1
                    font.bold: true
                }

                // ── 1. RENDERIZADO DE FLOWCHART Y STATE DIAGRAM ─────────────────
                Item {
                    id: flowchartGroup
                    visible: root.layoutResult && (root.layoutResult.type === "flowchart" || root.layoutResult.type === "stateDiagram")
                    anchors.fill: parent

                    // A. Subgrafos (Clusters de fondo)
                    Repeater {
                        model: (flowchartGroup.visible && root.layoutResult && root.layoutResult.subgraphs) ? root.layoutResult.subgraphs : []
                        delegate: Rectangle {
                            x: modelData.x
                            y: modelData.y
                            width: modelData.w
                            height: modelData.h
                            radius: 8
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.04)
                            border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                            border.width: 1

                            Rectangle {
                                anchors.top: parent.top
                                anchors.topMargin: 4
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: Math.min(parent.width - 12, subTitleText.implicitWidth + 16)
                                height: 20
                                radius: 4
                                color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.85)
                                border.color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.2)
                                border.width: 1

                                Text {
                                    id: subTitleText
                                    anchors.centerIn: parent
                                    text: modelData.title || modelData.id
                                    color: Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 11
                                    font.bold: true
                                    horizontalAlignment: Text.AlignHCenter
                                }
                            }
                        }
                    }

                    // B. Aristas (Líneas y Curvas Bézier detrás de los nodos)
                    Repeater {
                        model: (flowchartGroup.visible && root.layoutResult && root.layoutResult.edges) ? root.layoutResult.edges : []
                        delegate: Item {
                            anchors.fill: parent
                            Shape {
                                anchors.fill: parent
                                preferredRendererType: Shape.CurveRenderer
                                antialiasing: true

                                // Curva Bézier de la arista
                                ShapePath {
                                    strokeColor: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.45)
                                    strokeWidth: modelData.thick ? 2.8 : 1.6
                                    fillColor: "transparent"
                                    strokeStyle: modelData.strokeDash ? ShapePath.DashLine : ShapePath.SolidLine
                                    dashPattern: [4, 4]
                                    capStyle: ShapePath.RoundCap

                                    PathSvg {
                                        path: modelData.path
                                    }
                                }
                            }
                        }
                    }

                    // C. Nodos del grafo
                    Repeater {
                        model: {
                            if (!flowchartGroup.visible || !root.layoutResult || !root.layoutResult.nodes) return [];
                            var arr = [];
                            for (var k in root.layoutResult.nodes) arr.push(root.layoutResult.nodes[k]);
                            return arr;
                        }
                        delegate: Item {
                            x: modelData.x
                            y: modelData.y
                            width: modelData.w
                            height: modelData.h

                            // Para nodos start (estado inicial): círculo sólido
                            Rectangle {
                                visible: modelData.shape === "start"
                                anchors.fill: parent
                                radius: width / 2
                                color: Theme.accent
                            }

                            // Para nodos end (estado terminal): anillo exterior y punto interior
                            Rectangle {
                                visible: modelData.shape === "end"
                                anchors.fill: parent
                                radius: width / 2
                                color: "transparent"
                                border.color: Theme.accent
                                border.width: 1.5

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: Math.max(8, parent.width - 10)
                                    height: width
                                    radius: width / 2
                                    color: Theme.accent
                                }
                            }

                            // Para el resto de formas: Shape con PathSvg
                            Shape {
                                visible: modelData.shape !== "start" && modelData.shape !== "end"
                                anchors.fill: parent
                                preferredRendererType: Shape.CurveRenderer
                                antialiasing: true

                                ShapePath {
                                    strokeColor: Theme.accent
                                    strokeWidth: 1.5
                                    fillColor: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12)
                                    capStyle: ShapePath.RoundCap
                                    joinStyle: ShapePath.RoundJoin

                                    PathSvg {
                                        path: MermaidShapes.getShapePath(modelData.shape, modelData.w, modelData.h, 6)
                                    }
                                }
                            }

                            Text {
                                anchors.centerIn: parent
                                width: parent.width - 12
                                visible: modelData.shape !== "start" && modelData.shape !== "end"
                                text: modelData.label || ""
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeBody - 1
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                wrapMode: Text.Wrap
                                elide: Text.ElideRight
                            }
                        }
                    }

                    // D. Marcadores de flecha en extremos (renderizados sobre el borde de los nodos)
                    Repeater {
                        model: (flowchartGroup.visible && root.layoutResult && root.layoutResult.edges) ? root.layoutResult.edges : []
                        delegate: Item {
                            anchors.fill: parent
                            Shape {
                                anchors.fill: parent
                                preferredRendererType: Shape.CurveRenderer
                                antialiasing: true

                                ShapePath {
                                    strokeColor: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.75)
                                    strokeWidth: 1.2
                                    fillColor: (modelData.type === "arrow" || modelData.type === "circle") ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.75) : "transparent"

                                    PathSvg {
                                        path: MermaidShapes.getArrowPath(modelData.type, modelData.endX, modelData.endY, modelData.endAngle, 8)
                                    }
                                }
                            }
                        }
                    }

                    // E. Etiquetas de aristas
                    Repeater {
                        model: (flowchartGroup.visible && root.layoutResult && root.layoutResult.edges) ? root.layoutResult.edges : []
                        delegate: Rectangle {
                            visible: !!(modelData.label && modelData.label.trim() !== "")
                            x: modelData.labelX - width / 2
                            y: modelData.labelY - height / 2
                            width: edgeText.implicitWidth + 10
                            height: edgeText.implicitHeight + 4
                            radius: 4
                            color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.95)
                            border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.2)
                            border.width: 1

                            Text {
                                id: edgeText
                                anchors.centerIn: parent
                                text: modelData.label || ""
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeCaption
                                horizontalAlignment: Text.AlignHCenter
                            }
                        }
                    }
                }

                // ── 2. RENDERIZADO DE SEQUENCE DIAGRAM ───────────────────────────
                Item {
                    id: sequenceGroup
                    visible: root.layoutResult && root.layoutResult.type === "sequenceDiagram"
                    anchors.fill: parent

                    // Líneas de vida verticales
                    Repeater {
                        model: {
                            if (!sequenceGroup.visible || !root.layoutResult || !root.layoutResult.participants) return [];
                            var arr = [];
                            for (var pId in root.layoutResult.participants) arr.push(root.layoutResult.participants[pId]);
                            return arr;
                        }
                        delegate: Item {
                            anchors.fill: parent
                            Shape {
                                anchors.fill: parent
                                preferredRendererType: Shape.CurveRenderer
                                antialiasing: true

                                ShapePath {
                                    strokeColor: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.2)
                                    strokeWidth: 1.2
                                    strokeStyle: ShapePath.DashLine
                                    dashPattern: [4, 4]
                                    fillColor: "transparent"

                                    PathSvg {
                                        path: "M " + modelData.centerX + " " + (modelData.y + modelData.h) +
                                              " L " + modelData.centerX + " " + (root.layoutResult.lifeLineEndY || (parent.height - 20))
                                    }
                                }
                            }
                        }
                    }

                    // Cajas de participantes superiores
                    Repeater {
                        model: {
                            if (!sequenceGroup.visible || !root.layoutResult || !root.layoutResult.participants) return [];
                            var arr2 = [];
                            for (var pk in root.layoutResult.participants) arr2.push(root.layoutResult.participants[pk]);
                            return arr2;
                        }
                        delegate: Rectangle {
                            x: modelData.x
                            y: modelData.y
                            width: modelData.w
                            height: modelData.h
                            radius: modelData.isActor ? 16 : 8
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.15)
                            border.color: Theme.accent
                            border.width: 1.4

                            Text {
                                anchors.centerIn: parent
                                text: modelData.label
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeBody - 1
                                font.bold: true
                            }
                        }
                    }

                    // Cajas de participantes inferiores (pie de línea de vida)
                    Repeater {
                        model: {
                            if (!sequenceGroup.visible || !root.layoutResult || !root.layoutResult.participants) return [];
                            var arrBottom = [];
                            for (var pb in root.layoutResult.participants) arrBottom.push(root.layoutResult.participants[pb]);
                            return arrBottom;
                        }
                        delegate: Rectangle {
                            x: modelData.x
                            y: root.layoutResult.lifeLineEndY || (parent.height - modelData.h - 10)
                            width: modelData.w
                            height: modelData.h
                            radius: modelData.isActor ? 16 : 8
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12)
                            border.color: Theme.accent
                            border.width: 1.4

                            Text {
                                anchors.centerIn: parent
                                text: modelData.label
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeBody - 1
                                font.bold: true
                            }
                        }
                    }

                    // Mensajes horizontales
                    Repeater {
                        model: (sequenceGroup.visible && root.layoutResult && root.layoutResult.messages) ? root.layoutResult.messages : []
                        delegate: Item {
                            width: parent.width
                            height: 36
                            y: modelData.y - 18

                            Shape {
                                anchors.fill: parent
                                preferredRendererType: Shape.CurveRenderer
                                antialiasing: true

                                ShapePath {
                                    strokeColor: Theme.accent
                                    strokeWidth: 1.5
                                    fillColor: "transparent"
                                    strokeStyle: modelData.dotted ? ShapePath.DashLine : ShapePath.SolidLine
                                    dashPattern: [4, 4]

                                    PathSvg {
                                        path: "M " + modelData.startX + " 18 L " + modelData.endX + " 18"
                                    }
                                }

                                // Flecha de destino
                                ShapePath {
                                    strokeColor: Theme.accent
                                    strokeWidth: 1.5
                                    fillColor: modelData.arrow === "arrow" ? Theme.accent : "transparent"

                                    PathSvg {
                                        path: {
                                            var angle = modelData.endX > modelData.startX ? 0 : Math.PI;
                                            return MermaidShapes.getArrowPath("arrow", modelData.endX, 18, angle, 8);
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                anchors.centerIn: msgText
                                width: msgText.implicitWidth + 8
                                height: msgText.implicitHeight + 2
                                radius: 3
                                color: Theme.surface
                                opacity: 0.95
                            }

                            Text {
                                id: msgText
                                x: (modelData.startX + modelData.endX) / 2 - implicitWidth / 2
                                y: 0
                                text: modelData.text
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeCaption
                            }
                        }
                    }

                    // Notas
                    Repeater {
                        model: (sequenceGroup.visible && root.layoutResult && root.layoutResult.notes) ? root.layoutResult.notes : []
                        delegate: Rectangle {
                            x: modelData.x
                            y: modelData.y
                            width: modelData.w
                            height: modelData.h
                            radius: 4
                            color: Qt.rgba(Theme.warning.r, Theme.warning.g, Theme.warning.b, 0.18)
                            border.color: Theme.warning
                            border.width: 1

                            Text {
                                anchors.centerIn: parent
                                text: modelData.text
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeCaption
                            }
                        }
                    }
                }

                // ── 3. RENDERIZADO DE PIE CHART ──────────────────────────────────
                Item {
                    id: pieGroup
                    visible: root.layoutResult && root.layoutResult.type === "pie"
                    anchors.fill: parent

                    Repeater {
                        model: (pieGroup.visible && root.layoutResult && root.layoutResult.slices) ? root.layoutResult.slices : []
                        delegate: Item {
                            anchors.fill: parent
                            Shape {
                                anchors.fill: parent
                                preferredRendererType: Shape.CurveRenderer
                                antialiasing: true

                                ShapePath {
                                    strokeColor: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.8)
                                    strokeWidth: 2
                                    fillColor: root.pieSliceColor(index)

                                    PathSvg {
                                        path: modelData.path
                                    }
                                }
                            }
                        }
                    }

                    // Porcentajes dentro de cada porción
                    Repeater {
                        model: (pieGroup.visible && root.layoutResult && root.layoutResult.slices) ? root.layoutResult.slices : []
                        delegate: Text {
                            visible: modelData.percent >= 5 && typeof modelData.labelX === "number"
                            x: modelData.labelX - implicitWidth / 2
                            y: modelData.labelY - implicitHeight / 2
                            text: modelData.percent + "%"
                            color: Theme.textOn(root.pieSliceColor(index))
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                            font.bold: true
                        }
                    }

                    // Leyenda de torta al costado
                    Column {
                        x: (root.layoutResult && typeof root.layoutResult.legendX === "number") ? root.layoutResult.legendX : 240
                        y: (root.layoutResult && typeof root.layoutResult.legendY === "number") ? root.layoutResult.legendY : 20
                        spacing: 8
                        visible: pieGroup.visible

                        Repeater {
                            model: (pieGroup.visible && root.layoutResult && root.layoutResult.slices) ? root.layoutResult.slices : []
                            delegate: RowLayout {
                                spacing: 8
                                Rectangle {
                                    width: 12; height: 12
                                    radius: 3
                                    color: root.pieSliceColor(index)
                                }
                                Text {
                                    text: modelData.label + " (" + modelData.percent + "%)"
                                    color: Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeCaption
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
