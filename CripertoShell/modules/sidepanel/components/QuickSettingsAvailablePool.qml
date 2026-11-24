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

    property Item panelRoot: null
    property Item dragHost: null
    readonly property Item effectiveDragHost: dragHost ? dragHost : panelRoot
    property bool expandFull: false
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
        if (!poolRoot.visible || !poolRoot.effectiveDragHost) return false;
        var pt = poolRoot.mapFromItem(poolRoot.effectiveDragHost, panelX, panelY);
        return pt && pt.x >= 0 && pt.x <= poolRoot.width && pt.y >= -8 && pt.y <= poolRoot.height;
    }

    Layout.fillWidth: true
    Layout.fillHeight: !poolRoot.expandFull
    implicitHeight: poolMainCol.implicitHeight + 24
    Layout.preferredHeight: poolRoot.expandFull ? (poolMainCol.implicitHeight + 24) : -1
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
        id: poolMainCol
        x: 12
        y: 12
        width: parent.width - 24
        height: poolRoot.expandFull ? implicitHeight : (parent.height - 24)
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
            Layout.fillHeight: !poolRoot.expandFull
            Layout.preferredHeight: poolRoot.expandFull ? poolCol.implicitHeight : -1
            contentWidth: width
            contentHeight: poolCol.implicitHeight
            clip: !poolRoot.expandFull
            interactive: !poolRoot.expandFull && (!poolRoot.dragController || !poolRoot.dragController.active) && contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: CustomScrollBar {
                id: poolSb
                visible: !poolRoot.expandFull
            }

            ColumnLayout {
                id: poolCol
                width: poolFlick.width - poolSb.reservedSpace
                spacing: 12

                // Barras de sliders disponibles (Volumen y Brillo) con su diseño real
                Repeater {
                    model: ["volume", "brightness"]

                    delegate: QuickSettingSliderCard {
                        required property string modelData
                        visible: modelData === "volume" ? !SidePanelConfig.hasVolumeRow : !SidePanelConfig.hasBrightnessRow
                        Layout.fillWidth: true
                        sliderKind: modelData
                        panelRoot: poolRoot.panelRoot
                        dragController: poolRoot.dragController
                        dragHost: poolRoot.effectiveDragHost
                        editMode: true
                        isPoolPreview: true
                        isDragSourceGhost: poolRoot.dragController
                            && poolRoot.dragController.active
                            && poolRoot.dragController.dragKind === modelData
                            && poolRoot.dragController.sourceOrigin === "pool"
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
                            dragHost: poolRoot.effectiveDragHost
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
                    visible: poolRoot.availableIds.length === 0 && SidePanelConfig.hasVolumeRow && SidePanelConfig.hasBrightnessRow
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
