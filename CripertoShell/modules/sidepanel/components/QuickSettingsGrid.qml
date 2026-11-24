import CripertoShell 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts

// QuickSettingsGrid.qml — Grilla dinámica estilo Android:
// - Modo normal: cero textos/botones de cabecera (solo botones y barra de volumen).
// - Long-press > 3s en cualquier botón o volumen abre editMode.
// - Filas automáticas (1..4 ítems por fila, sin casillas vacías) animadas con SpringAnimation.
// - Tope estricto <= 50% de la altura vertical del SidePanel (sin contar Batería ni Notificaciones).
ColumnLayout {
    id: qsGrid

    Layout.fillWidth: true
    spacing: 10

    property Item panelRoot
    property var dragController: null
    property bool editMode: false

    readonly property color _offText: (panelRoot && panelRoot.wifiOffTextColor !== undefined) ? panelRoot.wifiOffTextColor : Theme.text
    readonly property color _offColor: (panelRoot && panelRoot.wifiOffColor !== undefined) ? panelRoot.wifiOffColor : Theme.elevatedSurface(Theme.surface, 0.14, -0.10, 1.0)
    readonly property color _volAccent: Theme.readableOn(Theme.accent, _offColor, 4.0)

    readonly property var rowsModel: SidePanelConfig.quickSettingsRows || []
    readonly property int maxRows: SidePanelConfig.maxQuickRows

    ListModel {
        id: rowsListModel
    }

    // Sincroniza filas in-place para mantener vivos los delegados de QuickSettingsAnimatedRow
    // y permitir que SpringAnimation interpole x/width al agregar/quitar botones.
    function _syncRowsModel() {
        var src = SidePanelConfig.toJsArray(qsGrid.rowsModel);
        while (rowsListModel.count > src.length) {
            rowsListModel.remove(rowsListModel.count - 1);
        }
        for (var i = 0; i < src.length; i++) {
            var r = src[i];
            var rType = (r && r.type) ? String(r.type) : "tiles";
            var items = (r && rType === "tiles") ? SidePanelConfig.toJsArray(r.items) : [];
            var itemsJsonStr = JSON.stringify(items);
            if (i < rowsListModel.count) {
                var cur = rowsListModel.get(i);
                if (rType === "tiles") {
                    if (cur.rowType !== rType) rowsListModel.setProperty(i, "rowType", rType);
                    if (cur.itemsJson !== itemsJsonStr) rowsListModel.setProperty(i, "itemsJson", itemsJsonStr);
                } else {
                    if (cur.itemsJson !== itemsJsonStr) rowsListModel.setProperty(i, "itemsJson", itemsJsonStr);
                    if (cur.rowType !== rType) rowsListModel.setProperty(i, "rowType", rType);
                }
            } else {
                rowsListModel.append({
                    "rowType": rType,
                    "itemsJson": itemsJsonStr
                });
            }
        }
    }

    onRowsModelChanged: _syncRowsModel()
    Component.onCompleted: _syncRowsModel()

    readonly property real maxSectionHeight: panelRoot && panelRoot.height > 0
        ? Math.max(140, Math.floor(panelRoot.height * 0.50))
        : 400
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
        if (!panelRoot || !rowsCol) return { zone: "" };
        var pt = rowsCol.mapFromItem(panelRoot, panelX, panelY);
        if (!pt) return { zone: "" };

        var count = rowsRepeater.count;
        if (pt.x < -16 || pt.x > rowsCol.width + 16 || pt.y < -20 || pt.y > rowsCol.height + 28) {
            return { zone: "" };
        }

        if (dragKind === "volume") {
            if (sourceOrigin === "pool" && count >= qsGrid.maxRows) {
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
            return { zone: "grid_volume_move", newRowIdx: volBoundary };
        }

        // Determinar si es posible crear una fila nueva
        var srcRow = (sourceOrigin === "grid" && sourceRow >= 0 && sourceRow < qsGrid.rowsModel.length)
            ? qsGrid.rowsModel[sourceRow]
            : null;
        var srcItems = (srcRow && srcRow.type === "tiles") ? SidePanelConfig.toJsArray(srcRow.items) : [];
        var willDropSrcRow = (srcRow && srcRow.type === "tiles" && srcItems.length === 1);
        var canNewRow = (sourceOrigin === "pool")
            ? (count < qsGrid.maxRows)
            : ((willDropSrcRow ? count : count + 1) <= qsGrid.maxRows);

        if (count === 0) {
            return { zone: "grid_new_row", newRowIdx: 0 };
        }

        // Borde superior de la primera fila o borde inferior de la última fila
        var firstItem = rowsRepeater.itemAt(0);
        var lastItem = rowsRepeater.itemAt(count - 1);
        if (firstItem && pt.y < firstItem.y + 8 && canNewRow) {
            return { zone: "grid_new_row", newRowIdx: 0 };
        }
        if (lastItem && pt.y > lastItem.y + lastItem.height - 8 && canNewRow) {
            return { zone: "grid_new_row", newRowIdx: count };
        }

        // Gaps entre filas
        for (var g = 0; g < count - 1; g++) {
            var cur = rowsRepeater.itemAt(g);
            var nxt = rowsRepeater.itemAt(g + 1);
            if (!cur || !nxt) continue;
            var midGap = (cur.y + cur.height + nxt.y) * 0.5;
            if (Math.abs(pt.y - midGap) <= 10 && canNewRow) {
                return { zone: "grid_new_row", newRowIdx: g + 1 };
            }
        }

        // Dentro de una fila concreta
        for (var i = 0; i < count; i++) {
            var rowItem = rowsRepeater.itemAt(i);
            if (!rowItem) continue;
            if (pt.y >= rowItem.y - 4 && pt.y <= rowItem.y + rowItem.height + 4) {
                var rowData = qsGrid.rowsModel[i];
                if (!rowData) continue;

                if (rowData.type === "volume") {
                    if (!canNewRow) return { zone: "" };
                    var above = pt.y < (rowItem.y + rowItem.height * 0.5);
                    return { zone: "grid_new_row", newRowIdx: above ? i : i + 1 };
                }

                var rowItems = SidePanelConfig.toJsArray(rowData.items);
                var canAccept = (i === sourceRow) || (rowItems.length < SidePanelConfig.maxTilesPerRow);
                if (canAccept && rowItem.tilesRowRef) {
                    var slotIdx = rowItem.tilesRowRef.computeDropIndex(pt.x);
                    if (i === sourceRow && rowItems.length > 0) {
                        slotIdx = Math.max(0, Math.min(rowItems.length - 1, slotIdx));
                    }
                    return { zone: "grid_row", row: i, slot: slotIdx };
                }

                // Fila llena (4 ítems): ofrecer nueva fila arriba/abajo si entra
                if (canNewRow) {
                    var upperHalf = pt.y < (rowItem.y + rowItem.height * 0.5);
                    return { zone: "grid_new_row", newRowIdx: upperHalf ? i : i + 1 };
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
        visible: qsGrid.editMode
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
                    layer.enabled: visible && !GamemodeService.gamemodeActive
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
                layer.enabled: visible && !GamemodeService.gamemodeActive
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
                    layer.enabled: visible && !GamemodeService.gamemodeActive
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

    // ── Área de filas con tope estricto <= 50% de altura vertical ──
    Flickable {
        id: gridFlick
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(rowsCol.implicitHeight, qsGrid.maxViewportHeight)
        contentWidth: width
        contentHeight: rowsCol.implicitHeight
        clip: true
        interactive: (!qsGrid.dragController || !qsGrid.dragController.active) && contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: CustomScrollBar { id: qsVbar }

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
                    required property int index

                    readonly property int rowIndex: index
                    readonly property var itemsArr: {
                        if (rowType !== "tiles" || !itemsJson) return [];
                        try {
                            var parsed = JSON.parse(itemsJson);
                            return SidePanelConfig.toJsArray(parsed);
                        } catch (e) {
                            return [];
                        }
                    }
                    readonly property Item tilesRowRef: rowType === "tiles" ? animTilesRow : null

                    Layout.fillWidth: true
                    implicitHeight: 52
                    height: 52

                    // ── TIPO 1: FILA AUTOMÁTICA DE BOTONES (1..4 con SpringAnimation) ──
                    QuickSettingsAnimatedRow {
                        id: animTilesRow
                        visible: rowBlock.rowType === "tiles"
                        anchors.fill: parent
                        rowIndex: rowBlock.rowIndex
                        itemsArr: rowBlock.itemsArr
                        catalog: qsGrid.qsCatalog
                        dragController: qsGrid.dragController
                        panelRoot: qsGrid.panelRoot
                        gridRoot: qsGrid
                        editMode: qsGrid.editMode

                        onLongPressEditRequested: qsGrid.editMode = true
                        onTileMountChanged: (tileId, itemRef, unregister) => {
                            if (unregister) qsGrid._unregisterTileItem(tileId, itemRef);
                            else qsGrid._registerTileItem(tileId, itemRef);
                        }
                        onTileGeomChanged: tileId => qsGrid._notifyGeom(tileId)
                    }

                    // ── TIPO 2: BARRA DE VOLUMEN (Ancho fijo al 100% de la fila = 4 columnas) ──
                    Rectangle {
                        id: volBarCard
                        visible: rowBlock.rowType === "volume"
                        anchors.fill: parent
                        radius: 16
                        clip: true
                        color: qsGrid._offColor
                        opacity: (qsGrid.dragController && qsGrid.dragController.active && qsGrid.dragController.dragKind === "volume" && qsGrid.dragController.sourceOrigin === "grid") ? 0.22 : 1.0
                        border.width: qsGrid.editMode ? 1 : 0
                        border.color: qsGrid.editMode ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.20) : "transparent"

                        property bool _volHoldVisual: false
                        property bool _volHoldConsumed: false

                        function startVolHold() {
                            if (qsGrid.editMode) return;
                            _volHoldConsumed = false;
                            _volHoldVisual = false;
                            volHoldTimer.restart();
                            volHoldVisualTimer.restart();
                        }
                        function cancelVolHold() {
                            volHoldTimer.stop();
                            volHoldVisualTimer.stop();
                            _volHoldVisual = false;
                        }

                        Timer {
                            id: volHoldVisualTimer
                            interval: 280
                            repeat: false
                            onTriggered: {
                                if (volHoldTimer.running && !qsGrid.editMode) {
                                    volBarCard._volHoldVisual = true;
                                }
                            }
                        }

                        Timer {
                            id: volHoldTimer
                            interval: 3000
                            repeat: false
                            onTriggered: {
                                volBarCard._volHoldVisual = false;
                                volBarCard._volHoldConsumed = true;
                                qsGrid.editMode = true;
                            }
                        }

                        // Fondo receptor de long-press 3s fuera del slider thumb
                        MouseArea {
                            anchors.fill: parent
                            z: -1
                            enabled: !qsGrid.editMode
                            onPressed: volBarCard.startVolHold()
                            onReleased: volBarCard.cancelVolHold()
                            onCanceled: volBarCard.cancelVolHold()
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 10
                            enabled: !qsGrid.editMode

                            // Botón Altavoz (Mute + long-press 3s)
                            Rectangle {
                                width: 38
                                height: 38
                                radius: 14
                                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)

                                Image {
                                    anchors.centerIn: parent
                                    width: 18
                                    height: 18
                                    source: Theme.iconsPath + (qsGrid.panelRoot && qsGrid.panelRoot.volumeMuted
                                        ? "audio-volume-muted.svg"
                                        : ((qsGrid.panelRoot && qsGrid.panelRoot.volumeLevel > 0.5) ? "audio-volume-high.svg" : "audio-volume-low.svg"))
                                    sourceSize: Qt.size(18, 18)
                                    layer.enabled: visible && !GamemodeService.gamemodeActive
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: qsGrid._volAccent
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onPressed: volBarCard.startVolHold()
                                    onReleased: volBarCard.cancelVolHold()
                                    onCanceled: volBarCard.cancelVolHold()
                                    onClicked: {
                                        if (volBarCard._volHoldConsumed) {
                                            volBarCard._volHoldConsumed = false;
                                            return;
                                        }
                                        if (qsGrid.panelRoot && qsGrid.panelRoot.sink && qsGrid.panelRoot.sink.audio) {
                                            qsGrid.panelRoot.sink.audio.muted = !qsGrid.panelRoot.sink.audio.muted;
                                        }
                                    }
                                }
                            }

                            // Slider y porcentaje
                            VolumeSliderRow {
                                Layout.fillWidth: true
                                spacing: 10
                                node: qsGrid.panelRoot ? qsGrid.panelRoot.sink : null
                                trackHeight: 24
                                railHeight: 8
                                railRadius: 4
                                thumbWidth: 10
                                thumbHeight: 24
                                thumbRadius: 5
                                clampThumbToWidth: true
                                animateThumbScale: false
                                percentageWidth: 38
                                percentageColor: Qt.rgba(qsGrid._offText.r, qsGrid._offText.g, qsGrid._offText.b, 0.85)
                                percentagePixelSize: Theme.fontSizeSubheading
                                railBgColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                                progressColor: Theme.accent
                                mutedProgressColor: Theme.accent
                                thumbColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1.0, Theme.accent.hsvValue + 0.15), 0.95)
                            }

                            // Botón Chevron Mixer / Audio Submenu
                            Rectangle {
                                id: volChevBtn
                                width: 38
                                height: 38
                                radius: 14
                                clip: true
                                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                                opacity: (qsGrid.panelRoot && qsGrid.panelRoot.morphingVolCardElevated) ? 0 : 1

                                Component.onCompleted: {
                                    qsGrid._volChevronItem = volChevBtn;
                                    Qt.callLater(qsGrid._notifyVolGeom);
                                }
                                Component.onDestruction: {
                                    if (qsGrid._volChevronItem === volChevBtn) qsGrid._volChevronItem = null;
                                }
                                onXChanged: qsGrid._notifyVolGeom()
                                onYChanged: qsGrid._notifyVolGeom()
                                onWidthChanged: qsGrid._notifyVolGeom()
                                onHeightChanged: qsGrid._notifyVolGeom()

                                Image {
                                    anchors.centerIn: parent
                                    width: 16
                                    height: 16
                                    source: Theme.iconsPath + "chevron-right.svg"
                                    sourceSize: Qt.size(16, 16)
                                    layer.enabled: visible && !GamemodeService.gamemodeActive
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: qsGrid._volAccent
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onPressed: volBarCard.startVolHold()
                                    onReleased: volBarCard.cancelVolHold()
                                    onCanceled: volBarCard.cancelVolHold()
                                    onClicked: {
                                        if (volBarCard._volHoldConsumed) {
                                            volBarCard._volHoldConsumed = false;
                                            return;
                                        }
                                        if (qsGrid.panelRoot) qsGrid.panelRoot.openMorphMenu("vol");
                                    }
                                }
                            }
                        }

                        // Barra sutil de progreso en pulsación 3s sobre volumen
                        Rectangle {
                            z: 15
                            anchors.left: parent.left
                            anchors.bottom: parent.bottom
                            height: 3
                            radius: 1.5
                            color: Theme.accent
                            visible: volBarCard._volHoldVisual
                            width: 0

                            NumberAnimation on width {
                                running: volBarCard._volHoldVisual
                                from: 0
                                to: volBarCard.width
                                duration: 2720
                                easing.type: Easing.Linear
                            }
                        }

                        // Drag de la fila de volumen en editMode
                        MouseArea {
                            anchors.fill: parent
                            z: 20
                            visible: qsGrid.editMode
                            preventStealing: true
                            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor

                            property real _px: 0
                            property real _py: 0
                            property bool _dragging: false

                            onPressed: mouse => { _px = mouse.x; _py = mouse.y; _dragging = false; }
                            onPositionChanged: mouse => {
                                if (!pressed) return;
                                var pt = volBarCard.mapToItem(qsGrid.panelRoot, mouse.x, mouse.y);
                                if (!_dragging && ((mouse.x - _px) * (mouse.x - _px) + (mouse.y - _py) * (mouse.y - _py)) >= 36) {
                                    _dragging = true;
                                    if (qsGrid.dragController) {
                                        qsGrid.dragController.beginDrag({
                                            kind: "volume",
                                            tileId: "volume",
                                            origin: "grid",
                                            row: rowBlock.rowIndex,
                                            idx: 0,
                                            panelX: pt.x,
                                            panelY: pt.y,
                                            grabOffsetX: _px,
                                            grabOffsetY: _py,
                                            width: volBarCard.width,
                                            height: volBarCard.height,
                                            compact: false
                                        });
                                    }
                                }
                                if (_dragging && qsGrid.dragController) {
                                    qsGrid.dragController.updateDrag(pt.x, pt.y);
                                }
                            }
                            onReleased: mouse => {
                                if (_dragging) {
                                    _dragging = false;
                                    var pt = volBarCard.mapToItem(qsGrid.panelRoot, mouse.x, mouse.y);
                                    if (qsGrid.dragController) qsGrid.dragController.endDrag(pt.x, pt.y);
                                }
                            }
                            onCanceled: {
                                if (_dragging) {
                                    _dragging = false;
                                    if (qsGrid.dragController) qsGrid.dragController.cancelDrag();
                                }
                            }
                        }
                    }
                }
            }
            } // end rowsCol

            // Indicador horizontal para crear fila nueva o mover la barra de volumen
            Rectangle {
                id: rowDropLine
                z: 40
                visible: qsGrid.dragController
                    && qsGrid.dragController.active
                    && (qsGrid.dragController.dropTargetZone === "grid_new_row" || qsGrid.dragController.dropTargetZone === "grid_volume_move")
                width: rowsCol.width
                height: 4
                radius: 2
                color: Theme.accent
                x: 0
                y: {
                    if (!visible) return 0;
                    var idx = qsGrid.dragController.dropNewRowIndex;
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
