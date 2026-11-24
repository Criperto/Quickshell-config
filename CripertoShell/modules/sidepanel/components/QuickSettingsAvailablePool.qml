import CripertoShell 1.0
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts

// QuickSettingsAvailablePool.qml — Cajón inferior estilo Android que aparece en editMode
// ocultando las notificaciones, mostrando los botones no añadidos con su diseño real
// y actuando como zona de arrastre (agregar arriba / soltar aquí para quitar).
Rectangle {
    id: poolRoot

    required property Item panelRoot
    required property var dragController

    readonly property color _offColor: (panelRoot && panelRoot.wifiOffColor !== undefined)
        ? panelRoot.wifiOffColor
        : Theme.elevatedSurface(Theme.surface, 0.14, -0.10, 1.0)
    readonly property color _offText: (panelRoot && panelRoot.wifiOffTextColor !== undefined)
        ? panelRoot.wifiOffTextColor
        : Theme.textOn(_offColor)
    readonly property color _volAccent: Theme.readableOn(Theme.accent, _offColor, 4.0)

    readonly property bool isRemoveTarget: dragController
        && dragController.active
        && dragController.dropTargetZone === "pool_remove"
    readonly property bool isBlockedTarget: dragController
        && dragController.active
        && dragController.dropTargetZone === "pool_blocked"

    QuickSettingsCatalog {
        id: poolCatalog
        panelRoot: poolRoot.panelRoot
    }

    readonly property var availableIds: {
        var all = poolCatalog.allAvailableTiles();
        var ids = [];
        for (var i = 0; i < all.length; i++) {
            if (all[i] && all[i].id) ids.push(all[i].id);
        }
        return SidePanelConfig.availableTileIds(ids);
    }

    function containsPanelPoint(panelX, panelY) {
        if (!poolRoot.visible || !poolRoot.panelRoot) return false;
        var pt = poolRoot.mapFromItem(poolRoot.panelRoot, panelX, panelY);
        return pt && pt.x >= 0 && pt.x <= poolRoot.width && pt.y >= -8 && pt.y <= poolRoot.height;
    }

    Layout.fillWidth: true
    Layout.fillHeight: true
    radius: 18
    color: {
        if (isBlockedTarget) return Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.14);
        if (isRemoveTarget) return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16);
        return Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.28);
    }
    border.width: 1
    border.color: {
        if (isBlockedTarget) return Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.55);
        if (isRemoveTarget) return Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.55);
        return Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10);
    }

    Behavior on color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 150 }
    }
    Behavior on border.color {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        ColorAnimation { duration: 150 }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: {
                    if (poolRoot.isBlockedTarget)
                        return I18n.t("applets.quicksettings.min_one_required", "Debe quedar al menos 1 botón");
                    if (poolRoot.isRemoveTarget)
                        return I18n.t("applets.quicksettings.drop_to_remove", "Soltá aquí para quitar");
                    return I18n.t("applets.quicksettings.available_buttons", "Botones disponibles");
                }
                color: poolRoot.isBlockedTarget ? Theme.danger : (poolRoot.isRemoveTarget ? Theme.accent : Theme.text)
                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; bold: true }
                Layout.fillWidth: true
                elide: Text.ElideRight
            }

            Text {
                visible: !poolRoot.isRemoveTarget && !poolRoot.isBlockedTarget
                text: I18n.t("applets.quicksettings.drag_or_tap_hint", "Arrastrá o tocá")
                color: Theme.muted
                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
            }
        }

        Flickable {
            id: poolFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: poolCol.implicitHeight
            clip: true
            interactive: (!poolRoot.dragController || !poolRoot.dragController.active) && contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: CustomScrollBar { id: poolSb }

            ColumnLayout {
                id: poolCol
                width: poolFlick.width - poolSb.reservedSpace
                spacing: 12

                // Barra de volumen cuando está oculta (mismo aspecto real, ancho completo)
                Rectangle {
                    id: volPoolCard
                    visible: !SidePanelConfig.hasVolumeRow
                    Layout.fillWidth: true
                    height: 52
                    radius: 16
                    color: poolRoot._offColor
                    opacity: (poolRoot.dragController && poolRoot.dragController.active && poolRoot.dragController.dragKind === "volume" && poolRoot.dragController.sourceOrigin === "pool") ? 0.22 : 1.0
                    border.width: 1
                    border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.16)

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 10

                        Rectangle {
                            width: 38; height: 38; radius: 14
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                            Image {
                                anchors.centerIn: parent
                                width: 18; height: 18
                                source: Theme.iconsPath + "audio-volume-high.svg"
                                sourceSize: Qt.size(18, 18)
                                layer.enabled: visible && !GamemodeService.gamemodeActive
                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: poolRoot._volAccent }
                            }
                        }

                        VolumeSliderRow {
                            Layout.fillWidth: true
                            enabled: false
                            spacing: 10
                            node: poolRoot.panelRoot ? poolRoot.panelRoot.sink : null
                            trackHeight: 24
                            railHeight: 8
                            railRadius: 4
                            thumbWidth: 10
                            thumbHeight: 24
                            thumbRadius: 5
                            clampThumbToWidth: true
                            animateThumbScale: false
                            percentageWidth: 38
                            percentageColor: Qt.rgba(poolRoot._offText.r, poolRoot._offText.g, poolRoot._offText.b, 0.85)
                            percentagePixelSize: Theme.fontSizeSubheading
                            railBgColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                            progressColor: Theme.accent
                            mutedProgressColor: Theme.accent
                            thumbColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1.0, Theme.accent.hsvValue + 0.15), 0.95)
                        }

                        Rectangle {
                            width: 38; height: 38; radius: 14
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                            Image {
                                anchors.centerIn: parent
                                width: 16; height: 16
                                source: Theme.iconsPath + "chevron-right.svg"
                                sourceSize: Qt.size(16, 16)
                                layer.enabled: visible && !GamemodeService.gamemodeActive
                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: poolRoot._volAccent }
                            }
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        preventStealing: true
                        cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        property real _px: 0
                        property real _py: 0
                        property bool _dragging: false

                        onPressed: mouse => { _px = mouse.x; _py = mouse.y; _dragging = false; }
                        onPositionChanged: mouse => {
                            if (!pressed) return;
                            var pt = volPoolCard.mapToItem(poolRoot.panelRoot, mouse.x, mouse.y);
                            if (!_dragging && ((mouse.x - _px) * (mouse.x - _px) + (mouse.y - _py) * (mouse.y - _py)) >= 36) {
                                _dragging = true;
                                if (poolRoot.dragController) {
                                    poolRoot.dragController.beginDrag({
                                        kind: "volume",
                                        tileId: "volume",
                                        origin: "pool",
                                        row: -1,
                                        idx: -1,
                                        panelX: pt.x,
                                        panelY: pt.y,
                                        grabOffsetX: _px,
                                        grabOffsetY: _py,
                                        width: volPoolCard.width,
                                        height: volPoolCard.height,
                                        compact: false
                                    });
                                }
                            }
                            if (_dragging && poolRoot.dragController) {
                                poolRoot.dragController.updateDrag(pt.x, pt.y);
                            }
                        }
                        onReleased: mouse => {
                            if (_dragging) {
                                _dragging = false;
                                var pt = volPoolCard.mapToItem(poolRoot.panelRoot, mouse.x, mouse.y);
                                if (poolRoot.dragController) poolRoot.dragController.endDrag(pt.x, pt.y);
                            } else {
                                SidePanelConfig.addVolumeRow();
                            }
                        }
                        onCanceled: {
                            if (_dragging) {
                                _dragging = false;
                                if (poolRoot.dragController) poolRoot.dragController.cancelDrag();
                            }
                        }
                    }
                }

                // Grilla 2 columnas de tiles disponibles con su apariencia real
                Grid {
                    id: availGrid
                    Layout.fillWidth: true
                    columns: 2
                    columnSpacing: 12
                    rowSpacing: 12

                    readonly property real tileW: Math.max(80, (poolCol.width - columnSpacing) / 2)

                    Repeater {
                        model: poolRoot.availableIds

                        delegate: QuickSettingTile {
                            id: availTile
                            required property string modelData
                            readonly property bool isBeingDragged: poolRoot.dragController
                                && poolRoot.dragController.active
                                && poolRoot.dragController.sourceOrigin === "pool"
                                && poolRoot.dragController.tileId === availTile.modelData

                            width: availGrid.tileW
                            height: 52
                            tileSpec: poolCatalog.getTileSpec(availTile.modelData)
                            compactMode: false
                            interactive: true
                            editMode: true
                            hideWhenElevated: false
                            dragHost: poolRoot.panelRoot
                            isDragSourceGhost: isBeingDragged

                            onEditTapped: SidePanelConfig.appendTileSmart(availTile.modelData)
                            onDragStarted: (panelX, panelY, grabX, grabY, tileW, tileH, compact) => {
                                if (poolRoot.dragController) {
                                    poolRoot.dragController.beginDrag({
                                        kind: "tile",
                                        tileId: availTile.modelData,
                                        origin: "pool",
                                        row: -1,
                                        idx: -1,
                                        panelX: panelX,
                                        panelY: panelY,
                                        grabOffsetX: grabX,
                                        grabOffsetY: grabY,
                                        width: tileW,
                                        height: tileH,
                                        compact: false
                                    });
                                }
                            }
                            onDragMoved: (panelX, panelY) => {
                                if (poolRoot.dragController) poolRoot.dragController.updateDrag(panelX, panelY);
                            }
                            onDragEnded: (panelX, panelY) => {
                                if (poolRoot.dragController) poolRoot.dragController.endDrag(panelX, panelY);
                            }
                            onDragCanceled: {
                                if (poolRoot.dragController) poolRoot.dragController.cancelDrag();
                            }
                        }
                    }
                }

                // Estado vacío cuando todos los botones ya están agregados
                Item {
                    visible: poolRoot.availableIds.length === 0 && SidePanelConfig.hasVolumeRow
                    Layout.fillWidth: true
                    implicitHeight: 90

                    Text {
                        anchors.centerIn: parent
                        text: I18n.t("applets.quicksettings.all_added", "Todos los botones ya están en el panel")
                        color: Theme.muted
                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary }
                    }
                }
            }
        }
    }
}
