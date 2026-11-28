import CripertoShell 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell.Bluetooth

// QuickSettingsGrid.qml — Grilla dinámica estilo Android:
// - Modo normal: cero textos/botones de cabecera (solo botones y barra de volumen).
// - Long-press > 3s en cualquier botón o volumen abre editMode.
// - Filas automáticas (1..4 ítems por fila, sin casillas vacías) animadas con SpringAnimation.
// - Tope estricto <= 50% de la altura vertical del SidePanel (sin contar Batería ni Notificaciones).
ColumnLayout {
    id: qsGrid

    Layout.fillWidth: true
    spacing: 10

    property Item panelRoot: null
    property Item dragHost: null
    readonly property Item effectiveDragHost: dragHost ? dragHost : panelRoot
    property var dragController: null
    property bool editMode: false
    property bool showEditBar: true
    property bool expandFull: false
    property real maxHeightOverride: 0

    readonly property color _offText: (panelRoot && panelRoot.wifiOffTextColor !== undefined) ? panelRoot.wifiOffTextColor : Theme.text
    readonly property color _offColor: (panelRoot && panelRoot.wifiOffColor !== undefined) ? panelRoot.wifiOffColor : Theme.elevatedSurface(Theme.surface, 0.14, -0.10, 1.0)
    readonly property color _volAccent: Theme.readableOn(Theme.accent, _offColor, 4.0)

    readonly property var rowsModel: SidePanelConfig.quickSettingsRows || []
    readonly property int maxRows: SidePanelConfig.maxQuickRows
    property int visibleActiveItemsCount: 0

    ListModel {
        id: rowsListModel
    }

    // Sincroniza filas visibles in-place filtrando hardware Wi-Fi / BT ausente sin borrar
    // la configuración en disco, y mapeando sourceRowIndex exacto para drag & drop.
    function _syncRowsModel() {
        var src = SidePanelConfig.toJsArray(qsGrid.rowsModel);
        if (!qsGrid.qsCatalog.wifiHardwareAvailable && !qsGrid.qsCatalog.btHardwareAvailable &&
                SidePanelConfig.isStandardDefaultRows(src)) {
            src = SidePanelConfig.defaultRowsNoWireless();
        }
        var filtered = [];
        var activeCount = 0;

        for (var i = 0; i < src.length; i++) {
            var r = src[i];
            if (!r) continue;
            var rType = r.type ? String(r.type) : "tiles";
            if (rType === "tiles") {
                var rawItems = SidePanelConfig.toJsArray(r.items);
                var rawSpans = SidePanelConfig.normalizeRowSpans(rawItems.length, r.spans, r.spanScale);
                var visItems = [];
                var visSpans = [];
                var origIndices = [];
                for (var k = 0; k < rawItems.length; k++) {
                    var tid = String(rawItems[k] || "");
                    if (tid !== "" && qsGrid.qsCatalog.isTileSupported(tid)) {
                        visItems.push(tid);
                        visSpans.push(rawSpans[k] || SidePanelConfig.minTileSpan);
                        origIndices.push(k);
                    }
                }
                if (visItems.length > 0) {
                    activeCount += visItems.length;
                    filtered.push({
                        "rowType": "tiles",
                        "itemsJson": JSON.stringify(visItems),
                        "spansJson": JSON.stringify(SidePanelConfig.normalizeRowSpans(visItems.length, visSpans, SidePanelConfig.totalGridCols)),
                        "origIndicesJson": JSON.stringify(origIndices),
                        "sourceRowIndex": i
                    });
                }
            } else {
                activeCount += 1;
                filtered.push({
                    "rowType": rType,
                    "itemsJson": "[]",
                    "spansJson": "[]",
                    "origIndicesJson": "[]",
                    "sourceRowIndex": i
                });
            }
        }

        if (filtered.length === 0) {
            filtered.push({
                "rowType": "tiles",
                "itemsJson": JSON.stringify(["settings"]),
                "spansJson": JSON.stringify([SidePanelConfig.totalGridCols]),
                "origIndicesJson": JSON.stringify([0]),
                "sourceRowIndex": -1
            });
            activeCount = 1;
        }

        qsGrid.visibleActiveItemsCount = activeCount;

        while (rowsListModel.count > filtered.length) {
            rowsListModel.remove(rowsListModel.count - 1);
        }
        for (var j = 0; j < filtered.length; j++) {
            var f = filtered[j];
            if (j < rowsListModel.count) {
                var cur = rowsListModel.get(j);
                if (cur.rowType !== f.rowType) rowsListModel.setProperty(j, "rowType", f.rowType);
                if (cur.itemsJson !== f.itemsJson) rowsListModel.setProperty(j, "itemsJson", f.itemsJson);
                if (cur.spansJson !== f.spansJson) rowsListModel.setProperty(j, "spansJson", f.spansJson);
                if (cur.origIndicesJson !== f.origIndicesJson) rowsListModel.setProperty(j, "origIndicesJson", f.origIndicesJson);
                if (cur.sourceRowIndex !== f.sourceRowIndex) rowsListModel.setProperty(j, "sourceRowIndex", f.sourceRowIndex);
            } else {
                rowsListModel.append(f);
            }
        }
    }

    function _sourceRowAtBoundary(visBoundary) {
        if (visBoundary <= 0) {
            if (rowsListModel.count > 0) {
                var firstIdx = rowsListModel.get(0).sourceRowIndex;
                return firstIdx >= 0 ? firstIdx : 0;
            }
            return 0;
        }
        if (visBoundary >= rowsListModel.count) {
            return qsGrid.rowsModel.length;
        }
        var sr = rowsListModel.get(visBoundary).sourceRowIndex;
        return sr >= 0 ? sr : visBoundary;
    }

    Connections {
        target: WifiState
        function onWifiAvailableChanged() { qsGrid._syncRowsModel(); }
    }
    Connections {
        target: BluetoothState
        function onAvailableChanged() { qsGrid._syncRowsModel(); }
    }
    Connections {
        target: Bluetooth
        function onDefaultAdapterChanged() { qsGrid._syncRowsModel(); }
    }

    onRowsModelChanged: _syncRowsModel()
    Component.onCompleted: _syncRowsModel()

    readonly property real maxSectionHeight: maxHeightOverride > 0
        ? maxHeightOverride
        : (panelRoot && panelRoot.height > 0
            ? Math.max(140, Math.floor(panelRoot.height * 0.50))
            : 400)
    readonly property real chromeHeight: editBar.visible ? (editBar.implicitHeight + qsGrid.spacing) : 0
    readonly property real maxViewportHeight: Math.max(52, qsGrid.maxSectionHeight - chromeHeight)

    property var _tileItemsById: ({})
    property Item _volChevronItem: null

    function _registerTileItem(tileId, itemRef) {
        if (!tileId || !itemRef) return;
        var next = Object.assign({}, _tileItemsById);
        next[tileId] = itemRef;
        _tileItemsById = next;
        _notifyGeom(tileId);
    }

    function _unregisterTileItem(tileId, itemRef) {
        if (!tileId) return;
        if (_tileItemsById[tileId] !== itemRef) return;
        var next = Object.assign({}, _tileItemsById);
        delete next[tileId];
        _tileItemsById = next;
    }

    function _notifyGeom(tileId) {
        if (panelRoot && typeof panelRoot.refreshTileGeom === "function") {
            panelRoot.refreshTileGeom(tileId);
        }
    }

    function _notifyVolGeom() {
        if (panelRoot && typeof panelRoot.refreshVolumeChevronGeom === "function") {
            panelRoot.refreshVolumeChevronGeom();
        }
    }

    function getTileMountInfo(tileId) {
        if (!tileId || !panelRoot) return null;
        var item = _tileItemsById[tileId];
        if (!item || !item.visible || item.width <= 0 || item.height <= 0) return null;
        var pt = item.mapToItem(panelRoot, 0, 0);
        if (!pt) return null;
        return {
            x: pt.x,
            y: pt.y,
            width: item.width,
            height: item.height,
            compact: !!item.compactMode
        };
    }

    function getVolumeChevronMountInfo() {
        if (!_volChevronItem || !_volChevronItem.visible || !panelRoot || _volChevronItem.width <= 0) return null;
        var pt = _volChevronItem.mapToItem(panelRoot, 0, 0);
        if (!pt) return null;
        return {
            x: pt.x,
            y: pt.y,
            width: _volChevronItem.width,
            height: _volChevronItem.height
        };
    }

    function hitTestDrop(panelX, panelY, dragKind, sourceOrigin, sourceRow) {
        if (!effectiveDragHost || !rowsCol) return { zone: "" };
        var pt = rowsCol.mapFromItem(effectiveDragHost, panelX, panelY);
        if (!pt) return { zone: "" };

        var count = rowsRepeater.count;
        if (pt.x < -4 || pt.x > rowsCol.width + 4 || pt.y < -12 || pt.y > rowsCol.height + 20) {
            return { zone: "" };
        }

        if (dragKind === "volume" || dragKind === "brightness") {
            if (sourceOrigin === "pool" && qsGrid.rowsModel.length >= qsGrid.maxRows) {
                return { zone: "" };
            }
            var volBoundary = count;
            for (var v = 0; v < count; v++) {
                var vItem = rowsRepeater.itemAt(v);
                if (!vItem) continue;
                if (pt.y < (vItem.y + vItem.height * 0.5)) {
                    volBoundary = v;
                    break;
                }
            }
            return {
                zone: "grid_slider_move",
                newRowIdx: qsGrid._sourceRowAtBoundary(volBoundary),
                visualNewRowIdx: volBoundary
            };
        }

        // Determinar si es posible crear una fila nueva
        var srcRow = (sourceOrigin === "grid" && sourceRow >= 0 && sourceRow < qsGrid.rowsModel.length)
            ? qsGrid.rowsModel[sourceRow]
            : null;
        var srcItems = (srcRow && srcRow.type === "tiles") ? SidePanelConfig.toJsArray(srcRow.items) : [];
        var willDropSrcRow = (srcRow && srcRow.type === "tiles" && srcItems.length === 1);
        var cfgCount = qsGrid.rowsModel.length;
        var canNewRow = (sourceOrigin === "pool")
            ? (cfgCount < qsGrid.maxRows)
            : ((willDropSrcRow ? cfgCount : cfgCount + 1) <= qsGrid.maxRows);

        if (count === 0) {
            return { zone: "grid_new_row", newRowIdx: 0, visualNewRowIdx: 0 };
        }

        // Borde superior de la primera fila o borde inferior de la última fila
        var firstItem = rowsRepeater.itemAt(0);
        var lastItem = rowsRepeater.itemAt(count - 1);
        if (firstItem && pt.y < firstItem.y + 8 && canNewRow) {
            return { zone: "grid_new_row", newRowIdx: qsGrid._sourceRowAtBoundary(0), visualNewRowIdx: 0 };
        }
        if (lastItem && pt.y > lastItem.y + lastItem.height - 8 && canNewRow) {
            return { zone: "grid_new_row", newRowIdx: qsGrid._sourceRowAtBoundary(count), visualNewRowIdx: count };
        }

        // Gaps entre filas
        for (var g = 0; g < count - 1; g++) {
            var cur = rowsRepeater.itemAt(g);
            var nxt = rowsRepeater.itemAt(g + 1);
            if (!cur || !nxt) continue;
            var midGap = (cur.y + cur.height + nxt.y) * 0.5;
            if (Math.abs(pt.y - midGap) <= 10 && canNewRow) {
                return { zone: "grid_new_row", newRowIdx: qsGrid._sourceRowAtBoundary(g + 1), visualNewRowIdx: g + 1 };
            }
        }

        // Dentro de una fila concreta
        for (var i = 0; i < count; i++) {
            var rowItem = rowsRepeater.itemAt(i);
            if (!rowItem) continue;
            if (pt.y >= rowItem.y - 4 && pt.y <= rowItem.y + rowItem.height + 4) {
                var realIdx = rowItem.sourceRowIndex >= 0 ? rowItem.sourceRowIndex : i;
                var rowData = qsGrid.rowsModel[realIdx];
                if (!rowData) continue;

                if (rowData.type === "volume" || rowData.type === "brightness") {
                    if (!canNewRow) return { zone: "" };
                    var above = pt.y < (rowItem.y + rowItem.height * 0.5);
                    var vb = above ? i : i + 1;
                    return { zone: "grid_new_row", newRowIdx: qsGrid._sourceRowAtBoundary(vb), visualNewRowIdx: vb };
                }

                var rowItems = SidePanelConfig.toJsArray(rowData.items);
                var canAccept = (realIdx === sourceRow) || (rowItems.length < SidePanelConfig.maxTilesPerRow);
                if (canAccept && rowItem.tilesRowRef) {
                    var slotIdx = rowItem.tilesRowRef.computeDropIndex(pt.x);
                    if (realIdx === sourceRow && rowItems.length > 0) {
                        slotIdx = Math.max(0, Math.min(rowItems.length - 1, slotIdx));
                    }
                    return { zone: "grid_row", row: realIdx, slot: slotIdx };
                }

                // Fila llena (4 ítems): ofrecer nueva fila arriba/abajo si entra
                if (canNewRow) {
                    var upperHalf = pt.y < (rowItem.y + rowItem.height * 0.5);
                    var vBoundary = upperHalf ? i : i + 1;
                    return { zone: "grid_new_row", newRowIdx: qsGrid._sourceRowAtBoundary(vBoundary), visualNewRowIdx: vBoundary };
                }
                return { zone: "" };
            }
        }

        return { zone: "" };
    }

    readonly property QuickSettingsCatalog qsCatalog: QuickSettingsCatalog {
        panelRoot: qsGrid.panelRoot
    }

    // ── Barra compacta visible ÚNICAMENTE en editMode (ocultada por completo en modo normal) ──
    RowLayout {
        id: editBar
        visible: qsGrid.editMode && qsGrid.showEditBar
        Layout.fillWidth: true
        spacing: 8

        Text {
            text: qsGrid.rowsModel.length + "/" + qsGrid.maxRows + " " + I18n.t("applets.quicksettings.rows_label", "filas")
            color: qsGrid.rowsModel.length >= qsGrid.maxRows ? Theme.warning : Theme.muted
            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: true }
        }

        Item { Layout.fillWidth: true }

        // Acceso rápido a ConfigApp para crear botones personalizados
        Rectangle {
            height: 24
            implicitWidth: createRow.implicitWidth + 14
            radius: 8
            color: cfgMa.containsMouse
                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.24)
                : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

            RowLayout {
                id: createRow
                anchors.centerIn: parent
                spacing: 4

                Image {
                    width: 12; height: 12
                    source: Theme.iconsPath + "settings.svg"
                    sourceSize: Qt.size(12, 12)
                    layer.enabled: visible
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.text }
                }

                Text {
                    text: I18n.t("applets.quicksettings.custom_short", "Crear")
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: true }
                }
            }

            MouseArea {
                id: cfgMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    qsGrid.editMode = false;
                    ConfigAppState.select("sidepanel");
                    if (qsGrid.panelRoot) qsGrid.panelRoot.closeRequested();
                }
            }
        }

        // Restaurar layout por defecto
        Rectangle {
            width: 26; height: 24; radius: 8
            color: rstMa.containsMouse
                ? Qt.rgba(Theme.warning.r, Theme.warning.g, Theme.warning.b, 0.24)
                : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

            Image {
                anchors.centerIn: parent
                width: 12; height: 12
                source: Theme.iconsPath + "refresh.svg"
                sourceSize: Qt.size(12, 12)
                layer.enabled: visible
                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.text }
            }

            MouseArea {
                id: rstMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: SidePanelConfig.resetQuickSettingsLayout()
            }
        }

        // Salir del modo edición ("Listo")
        Rectangle {
            height: 24
            implicitWidth: doneRow.implicitWidth + 14
            radius: 8
            color: Theme.accent

            RowLayout {
                id: doneRow
                anchors.centerIn: parent
                spacing: 4

                Image {
                    width: 12; height: 12
                    source: Theme.iconsPath + "check.svg"
                    sourceSize: Qt.size(12, 12)
                    layer.enabled: visible
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.textOn(Theme.accent) }
                }

                Text {
                    text: I18n.t("applets.quicksettings.done", "Listo")
                    color: Theme.textOn(Theme.accent)
                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: true }
                }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: qsGrid.editMode = false
            }
        }
    }

    // ── Área de filas con tope estricto <= 50% de altura vertical (o expandida en ConfigApp) ──
    Flickable {
        id: gridFlick
        Layout.fillWidth: true
        Layout.preferredHeight: qsGrid.expandFull ? rowsCol.implicitHeight : Math.min(rowsCol.implicitHeight, qsGrid.maxViewportHeight)
        contentWidth: width
        contentHeight: rowsCol.implicitHeight
        clip: !qsGrid.expandFull
        interactive: !qsGrid.expandFull && (!qsGrid.dragController || (!qsGrid.dragController.active && !qsGrid.dragController.resizingActive)) && contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: CustomScrollBar {
            id: qsVbar
            suppressed: true
        }

        onContentYChanged: {
            for (var key in qsGrid._tileItemsById) {
                qsGrid._notifyGeom(key);
            }
            qsGrid._notifyVolGeom();
        }

        Item {
            id: rowsContainer
            width: gridFlick.width - qsVbar.reservedSpace
            implicitHeight: rowsCol.implicitHeight
            height: rowsCol.implicitHeight

            ColumnLayout {
                id: rowsCol
                anchors.left: parent.left
                anchors.right: parent.right
                spacing: 12

            Repeater {
                id: rowsRepeater
                model: rowsListModel

                delegate: Item {
                    id: rowBlock
                    required property string rowType
                    required property string itemsJson
                    required property string spansJson
                    required property string origIndicesJson
                    required property int sourceRowIndex
                    required property int index

                    readonly property int rowIndex: sourceRowIndex
                    readonly property var itemsArr: {
                        if (rowType !== "tiles" || !itemsJson) return [];
                        try {
                            var parsed = JSON.parse(itemsJson);
                            return SidePanelConfig.toJsArray(parsed);
                        } catch (e) {
                            console.warn("[QuickSettingsGrid] Invalid itemsJson:", e);
                            return [];
                        }
                    }
                    readonly property var spansArr: {
                        if (rowType !== "tiles" || !spansJson) return [];
                        try {
                            var parsed = JSON.parse(spansJson);
                            return SidePanelConfig.toJsArray(parsed);
                        } catch (e) {
                            console.warn("[QuickSettingsGrid] Invalid spansJson:", e);
                            return [];
                        }
                    }
                    readonly property var origIndicesArr: {
                        if (rowType !== "tiles" || !origIndicesJson) return [];
                        try {
                            var parsed = JSON.parse(origIndicesJson);
                            return SidePanelConfig.toJsArray(parsed);
                        } catch (e) {
                            console.warn("[QuickSettingsGrid] Invalid origIndicesJson:", e);
                            return [];
                        }
                    }
                    readonly property Item tilesRowRef: rowType === "tiles" ? animTilesRow : null

                    Layout.fillWidth: true
                    implicitHeight: 52
                    height: 52

                    // ── TIPO 1: FILA AUTOMÁTICA DE BOTONES (4 columnas con spans variables y SpringAnimation) ──
                    QuickSettingsAnimatedRow {
                        id: animTilesRow
                        visible: rowBlock.rowType === "tiles"
                        anchors.fill: parent
                        rowIndex: rowBlock.rowIndex
                        itemsArr: rowBlock.itemsArr
                        spansArr: rowBlock.spansArr
                        catalog: qsGrid.qsCatalog
                        dragController: qsGrid.dragController
                        panelRoot: qsGrid.panelRoot
                        dragHost: qsGrid.effectiveDragHost
                        gridRoot: qsGrid
                        editMode: qsGrid.editMode

                        onLongPressEditRequested: qsGrid.editMode = true
                        onTileMountChanged: (tileId, itemRef, unregister) => {
                            if (unregister) qsGrid._unregisterTileItem(tileId, itemRef);
                            else qsGrid._registerTileItem(tileId, itemRef);
                        }
                        onTileGeomChanged: tileId => qsGrid._notifyGeom(tileId)
                        onSpansCommitted: committedVisSpans => {
                            var sr = rowBlock.sourceRowIndex;
                            if (sr < 0 || sr >= qsGrid.rowsModel.length) return;
                            var rawRow = qsGrid.rowsModel[sr];
                            if (!rawRow || rawRow.type !== "tiles") return;
                            var rawItems = SidePanelConfig.toJsArray(rawRow.items);
                            var fullSpans = SidePanelConfig.normalizeRowSpans(rawItems.length, rawRow.spans, rawRow.spanScale);
                            var visToOrig = rowBlock.origIndicesArr;
                            if (visToOrig.length === rawItems.length) {
                                SidePanelConfig.setRowSpans(sr, committedVisSpans);
                                return;
                            }
                            for (var m = 0; m < committedVisSpans.length && m < visToOrig.length; m++) {
                                var oi = visToOrig[m];
                                if (oi >= 0 && oi < fullSpans.length) {
                                    fullSpans[oi] = committedVisSpans[m];
                                }
                            }
                            SidePanelConfig.setRowSpans(sr, fullSpans);
                        }
                    }

                    // ── TIPO 2: BARRA DE VOLUMEN O BRILLO (Ancho fijo al 100% = 4 columnas) ──
                    QuickSettingSliderCard {
                        id: sliderBarCard
                        visible: rowBlock.rowType === "volume" || rowBlock.rowType === "brightness"
                        anchors.fill: parent
                        sliderKind: rowBlock.rowType === "brightness" ? "brightness" : "volume"
                        panelRoot: qsGrid.panelRoot
                        dragController: qsGrid.dragController
                        dragHost: qsGrid.effectiveDragHost
                        rowIndex: rowBlock.rowIndex
                        editMode: qsGrid.editMode
                        isPoolPreview: false
                        isDragSourceGhost: qsGrid.dragController
                            && qsGrid.dragController.active
                            && qsGrid.dragController.dragKind === sliderKind
                            && qsGrid.dragController.sourceOrigin === "grid"
                        onLongPressEditRequested: qsGrid.editMode = true
                        onChevronMountChanged: (chevItem, unregister) => {
                            if (unregister) {
                                if (qsGrid._volChevronItem === chevItem) qsGrid._volChevronItem = null;
                            } else {
                                qsGrid._volChevronItem = chevItem;
                                Qt.callLater(qsGrid._notifyVolGeom);
                            }
                        }
                        onChevronGeomChanged: qsGrid._notifyVolGeom()
                    }
                }
            }
            } // end rowsCol

            // Indicador horizontal para crear fila nueva o mover slider (volumen / brillo)
            Rectangle {
                id: rowDropLine
                z: 40
                visible: qsGrid.dragController
                    && qsGrid.dragController.active
                    && (qsGrid.dragController.dropTargetZone === "grid_new_row" || qsGrid.dragController.dropTargetZone === "grid_slider_move")
                width: rowsCol.width
                height: 4
                radius: 2
                color: Theme.accent
                x: 0
                y: {
                    if (!visible) return 0;
                    var idx = qsGrid.dragController.dropVisualNewRowIndex;
                    var cnt = rowsRepeater.count;
                    if (cnt === 0 || idx <= 0) return 0;
                    if (idx >= cnt) return Math.max(0, rowsCol.height - 4);
                    var targetItem = rowsRepeater.itemAt(idx);
                    return targetItem ? Math.max(0, targetItem.y - 8) : 0;
                }
            }
        } // end rowsContainer
    }
}
