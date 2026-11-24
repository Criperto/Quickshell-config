import "."
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0

// SidePanelManager.qml — Vista integral del Panel Lateral en ConfigApp:
//   Tab 0: Apariencia y Comportamiento (SchemaForm reutilizado)
//   Tab 1: Grilla interactiva en vivo idéntica al SidePanel (drag & drop + barras Volumen/Brillo)
//   Tab 2: Botones personalizados (creador con MorphModalShell, blur de fondo y botones estándar)
Item {
    id: root

    property int activeTab: 0
    onActiveTabChanged: {
        if (activeTab !== 1 && cfgDragController.active) {
            cfgDragController.cancelDrag();
        }
    }

    readonly property bool _anyModalShowing: customBtnModal.isShowing
    readonly property bool _anyModalActive: customBtnModal.modalActive
    property real _bgBlurAmount: _anyModalShowing ? 1.0 : 0.0

    Behavior on _bgBlurAmount {
        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
        NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
    }

    QuickSettingsCatalog {
        id: previewCatalog
        panelRoot: null
    }

    readonly property var availableIds: {
        var all = previewCatalog.allAvailableTiles();
        var ids = [];
        for (var i = 0; i < all.length; i++) {
            if (all[i] && all[i].id) ids.push(all[i].id);
        }
        return SidePanelConfig.availableTileIds(ids);
    }

    function quickPlaceInGrid(btnId) {
        if (!btnId) return;
        SidePanelConfig.appendTileSmart(btnId);
        root.activeTab = 1;
    }

    QuickSettingsDragController {
        id: cfgDragController
        gridItem: cfgQsGrid
        poolItem: cfgAvailPool
    }

    ColumnLayout {
        id: mainCol
        anchors.fill: parent
        spacing: 12
        enabled: !root._anyModalActive
        opacity: 1.0 - (0.55 * root._bgBlurAmount)
        layer.enabled: root._bgBlurAmount > 0.005 && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive

        layer.effect: MultiEffect {
            autoPaddingEnabled: false
            blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
            blur: 0.78 * root._bgBlurAmount
            blurMax: Math.min(36, Math.max(16, HyprlandConfig.quickshellBlurMax))
        }

        // Cabecera unificada
        ColumnLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 10
            Layout.rightMargin: 10
            Layout.topMargin: 2
            spacing: 4

            Text {
                text: I18n.t("config.modules.sidepanel", "Panel lateral")
                color: Theme.text
                font { pixelSize: Theme.fontSizeDisplay; bold: true; family: Theme.fontFamilyDisplay }
            }

            Text {
                text: I18n.t("config.sidepanel.manager_subtitle", "Apariencia, grilla de ajustes rápidos y botones propios con scripts")
                color: Theme.muted
                font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
                Layout.fillWidth: true
                elide: Text.ElideRight
            }
        }

        // Pestañas
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 10
            Layout.rightMargin: 10
            spacing: 8

            SettingsTabPill {
                Layout.fillWidth: true
                label: I18n.t("config.sidepanel.tab_general", "General")
                active: root.activeTab === 0
                onClicked: root.activeTab = 0
            }
            SettingsTabPill {
                Layout.fillWidth: true
                label: I18n.t("config.sidepanel.tab_grid", "Grilla de botones")
                active: root.activeTab === 1
                onClicked: root.activeTab = 1
            }
            SettingsTabPill {
                Layout.fillWidth: true
                label: I18n.t("config.sidepanel.tab_custom", "Botones propios")
                active: root.activeTab === 2
                onClicked: root.activeTab = 2
            }
        }

        // Contenido por pestaña
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // ── TAB 0: General (SchemaForm nativo) ──
            SchemaForm {
                anchors.fill: parent
                visible: root.activeTab === 0
                moduleId: "sidepanel"
                showHeader: false
                showFooterButtons: true
            }

            // ── TAB 1: Editor interactivo real de SidePanel expandido (scroll global) ──
            Flickable {
                id: gridTabFlick
                anchors.fill: parent
                visible: root.activeTab === 1
                contentWidth: width
                contentHeight: gridTabCol.implicitHeight + 24
                clip: true
                interactive: !cfgDragController.active && contentHeight > height
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: CustomScrollBar { id: gridTabVbar }

                ColumnLayout {
                    id: gridTabCol
                    x: 10
                    width: gridTabFlick.width - 20 - gridTabVbar.reservedSpace
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: I18n.t("config.sidepanel.grid_info", "Las filas se ajustan solas a 1–4 botones (máx. 5 filas). Con 3 o 4 por fila se muestra solo el ícono.")
                            color: Theme.muted
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary }
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }

                        Rectangle {
                            height: 32
                            implicitWidth: countLbl.implicitWidth + 18
                            radius: 8
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                            Text {
                                id: countLbl
                                anchors.centerIn: parent
                                text: (SidePanelConfig.quickSettingsRows || []).length + " / " + SidePanelConfig.maxQuickRows
                                color: Theme.accent
                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; bold: true }
                            }
                        }

                        SettingsActionButton {
                            text: I18n.t("config.sidepanel.reset_grid", "Restaurar grilla")
                            btnColor: Theme.warning
                            implicitHeight: 32
                            fontSize: Theme.fontSizeBody
                            onClicked: SidePanelConfig.resetQuickSettingsLayout()
                        }
                    }

                    // Marco proporcional al SidePanel real completamente expandido (sin scroll interno)
                    Rectangle {
                        id: previewPanelCard
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: Math.min(parent.width, 420)
                        Layout.preferredHeight: previewCol.implicitHeight + 32
                        radius: 20
                        clip: true
                        color: Theme.elevatedSurface(Theme.surface, 0.10, -0.04, 0.88)
                        border.width: 1
                        border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)

                        ColumnLayout {
                            id: previewCol
                            x: 16
                            y: 16
                            width: parent.width - 32
                            spacing: 14

                            QuickSettingsGrid {
                                id: cfgQsGrid
                                panelRoot: null
                                dragHost: root
                                dragController: cfgDragController
                                editMode: true
                                showEditBar: false
                                expandFull: true
                            }

                            QuickSettingsAvailablePool {
                                id: cfgAvailPool
                                panelRoot: null
                                dragHost: root
                                dragController: cfgDragController
                                expandFull: true
                            }
                        }
                    }
                }
            }

            // ── TAB 2: Creador de Botones Personalizados ──
            Flickable {
                id: customTabFlick
                anchors.fill: parent
                visible: root.activeTab === 2
                contentWidth: width
                contentHeight: customTabCol.implicitHeight + 24
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: CustomScrollBar { id: customVbar }

                ColumnLayout {
                    id: customTabCol
                    x: 10
                    width: customTabFlick.width - 20 - customVbar.reservedSpace
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: I18n.t("config.sidepanel.custom_intro", "Creá botones propios con ícono, texto y scripts de ejecución o estado (sin submenú propio).")
                            color: Theme.muted
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary }
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }

                        SettingsActionButton {
                            id: newCustomBtn
                            text: "+ " + I18n.t("config.sidepanel.custom_new_btn", "Nuevo botón")
                            btnColor: Theme.accent
                            implicitHeight: 32
                            fontSize: Theme.fontSizeBody
                            onClicked: customBtnModal.openNew(newCustomBtn)
                        }
                    }

                    // Estado vacío sin subfondo ni borde extra
                    Item {
                        visible: (SidePanelConfig.customQuickButtons || []).length === 0
                        Layout.fillWidth: true
                        implicitHeight: Math.max(96, emptyCustomCol.implicitHeight + 36)

                        Column {
                            id: emptyCustomCol
                            anchors.centerIn: parent
                            spacing: 4
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: I18n.t("config.sidepanel.custom_empty", "Todavía no creaste botones personalizados")
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; bold: true }
                            }
                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: I18n.t("config.sidepanel.custom_empty_hint", "Pulsá \"+ Nuevo botón\" para asociar un comando o script bash.")
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
                            }
                        }
                    }

                    Repeater {
                        model: SidePanelConfig.customQuickButtons || []

                        delegate: Rectangle {
                            required property var modelData
                            readonly property var liveState: CustomQuickButtonService.stateFor(modelData.id)
                            readonly property string iconUrl: customBtnModal.resolvePreviewIcon(modelData.icon)

                            Layout.fillWidth: true
                            implicitHeight: cItemRow.implicitHeight + 20
                            radius: 12
                            color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                            border.width: 1
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)

                            RowLayout {
                                id: cItemRow
                                anchors { top: parent.top; left: parent.left; right: parent.right; margins: 10 }
                                spacing: 12

                                Rectangle {
                                    width: 40; height: 40; radius: 12
                                    color: liveState.active ? Theme.accent : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

                                    Image {
                                        anchors.centerIn: parent
                                        width: 20; height: 20
                                        source: iconUrl
                                        sourceSize: Qt.size(20, 20)
                                        fillMode: Image.PreserveAspectFit
                                        layer.enabled: (modelData.colorizeIcon !== false) && visible
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: liveState.active ? Theme.textOn(Theme.accent) : Theme.text
                                        }
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    Text {
                                        text: modelData.label
                                        color: Theme.text
                                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; bold: true }
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Text {
                                        text: modelData.onClickCommand
                                        color: Theme.muted
                                        font { family: Theme.fontFamilyMonospace; pixelSize: Theme.fontSizeSmall }
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Text {
                                        visible: modelData.statusCommand && modelData.statusCommand.trim() !== ""
                                        text: I18n.t("config.sidepanel.status_prefix", "Estado:") + " " + modelData.statusCommand
                                        color: Theme.accent
                                        font { family: Theme.fontFamilyMonospace; pixelSize: Theme.fontSizeSmall }
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }

                                SettingsActionButton {
                                    text: I18n.t("config.sidepanel.add_to_grid", "Agregar a grilla")
                                    btnColor: Theme.success
                                    implicitHeight: 30
                                    horizontalPadding: 12
                                    fontSize: Theme.fontSizeSmall
                                    onClicked: root.quickPlaceInGrid(modelData.id)
                                }

                                SettingsActionButton {
                                    id: editCustomBtn
                                    text: I18n.t("common.actions.edit", "Editar")
                                    btnColor: Theme.accent
                                    implicitHeight: 30
                                    horizontalPadding: 12
                                    fontSize: Theme.fontSizeSmall
                                    onClicked: customBtnModal.openEdit(modelData, editCustomBtn)
                                }

                                SettingsActionButton {
                                    text: I18n.t("common.actions.delete", "Eliminar")
                                    btnColor: Theme.danger
                                    implicitHeight: 30
                                    horizontalPadding: 12
                                    fontSize: Theme.fontSizeSmall
                                    onClicked: SidePanelConfig.deleteCustomButton(modelData.id)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Fantasma flotante compartido al arrastrar entre grilla y pool en Tab 1
    Item {
        anchors.fill: parent
        z: 90
        visible: root.activeTab === 1 && cfgDragController.active && !root._anyModalActive

        QuickSettingTile {
            visible: cfgDragController.active && cfgDragController.dragKind === "tile"
            x: cfgDragController.pointerX - cfgDragController.grabOffsetX
            y: cfgDragController.pointerY - cfgDragController.grabOffsetY
            width: cfgDragController.ghostWidth
            height: cfgDragController.ghostHeight
            scale: 1.04
            compactMode: cfgDragController.ghostCompact
            interactive: false
            editMode: false
            hideWhenElevated: false
            animateColor: false
            tileSpec: (cfgDragController.active && cfgDragController.dragKind === "tile")
                ? previewCatalog.getTileSpec(cfgDragController.tileId)
                : null

            layer.enabled: visible && !GamemodeService.gamemodeActive
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#99000000"
                shadowBlur: 0.7
                shadowVerticalOffset: 6
            }
        }

        QuickSettingSliderCard {
            visible: cfgDragController.active && (cfgDragController.dragKind === "volume" || cfgDragController.dragKind === "brightness")
            x: cfgDragController.pointerX - cfgDragController.grabOffsetX
            y: cfgDragController.pointerY - cfgDragController.grabOffsetY
            width: cfgDragController.ghostWidth
            height: cfgDragController.ghostHeight
            scale: 1.02
            sliderKind: cfgDragController.dragKind === "brightness" ? "brightness" : "volume"
            panelRoot: null
            interactive: false
            isFloatingGhost: true

            layer.enabled: visible && !GamemodeService.gamemodeActive
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#99000000"
                shadowBlur: 0.7
                shadowVerticalOffset: 6
            }
        }
    }

    // Modal creador/editor de botón personalizado con MorphModalShell y fondo difuminado
    SidePanelCustomButtonModal {
        id: customBtnModal
        contextMenu: sharedContextMenu
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
