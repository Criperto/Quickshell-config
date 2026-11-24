import "."
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0

// SidePanelManager.qml — Vista integral del Panel Lateral en ConfigApp:
//   Tab 0: Apariencia y Comportamiento (SchemaForm reutilizado)
//   Tab 1: Grilla de Ajustes Rápidos (modelo automático 1..4 por fila + barra de volumen)
//   Tab 2: Botones personalizados (creador con ícono, texto y scripts de usuario)
Item {
    id: root

    property int activeTab: 0
    property int insertTargetRow: -1
    readonly property bool insertPickerOpen: insertTargetRow >= 0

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

    function openRowInsertPicker(rowIdx) {
        insertTargetRow = rowIdx;
    }

    function closeRowInsertPicker() {
        insertTargetRow = -1;
    }

    function quickPlaceInGrid(btnId) {
        if (!btnId) return;
        SidePanelConfig.appendTileSmart(btnId);
        root.activeTab = 1;
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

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

            // ── TAB 0: General (SchemaForm nativo sin duplicar campos) ──
            SchemaForm {
                anchors.fill: parent
                visible: root.activeTab === 0
                moduleId: "sidepanel"
                showHeader: false
                showFooterButtons: true
            }

            // ── TAB 1: Editor visual automático de Grilla de Ajustes Rápidos ──
            Flickable {
                id: gridTabFlick
                anchors.fill: parent
                visible: root.activeTab === 1
                contentWidth: width
                contentHeight: gridTabCol.implicitHeight + 24
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: CustomScrollBar { id: gridVbar }

                ColumnLayout {
                    id: gridTabCol
                    x: 10
                    width: gridTabFlick.width - 20 - gridVbar.reservedSpace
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
                            height: 26
                            implicitWidth: countLbl.implicitWidth + 16
                            radius: 8
                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)
                            Text {
                                id: countLbl
                                anchors.centerIn: parent
                                text: (SidePanelConfig.quickSettingsRows || []).length + " / " + SidePanelConfig.maxQuickRows
                                color: Theme.accent
                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: true }
                            }
                        }
                    }

                    // Lista de filas activas (sin casillas vacías)
                    Repeater {
                        model: SidePanelConfig.quickSettingsRows || []

                        delegate: Rectangle {
                            id: cfgRowCard
                            required property var modelData
                            required property int index

                            readonly property int rowIndex: index
                            readonly property string rowType: (modelData && modelData.type) ? modelData.type : "tiles"
                            readonly property var itemsArr: (modelData && Array.isArray(modelData.items)) ? modelData.items : []
                            readonly property var allRows: SidePanelConfig.quickSettingsRows || []
                            readonly property bool canRemoveItem: SidePanelConfig.activeItemsCount > 1

                            Layout.fillWidth: true
                            implicitHeight: rowCardCol.implicitHeight + 20
                            radius: 12
                            color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                            border.width: 1
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)

                            ColumnLayout {
                                id: rowCardCol
                                anchors { top: parent.top; left: parent.left; right: parent.right; margins: 10 }
                                spacing: 8

                                // Cabecera de fila
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Text {
                                        text: cfgRowCard.rowType === "volume"
                                            ? I18n.t("applets.quicksettings.volume_row", "Volumen (ancho completo)")
                                            : (I18n.t("applets.quicksettings.row_n", "Fila") + " " + (cfgRowCard.rowIndex + 1) + " · " + cfgRowCard.itemsArr.length + " " + I18n.t("applets.quicksettings.cols_short", "col"))
                                        color: Theme.text
                                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary; bold: true }
                                        Layout.fillWidth: true
                                    }

                                    // Agregar botón directo a esta fila si tiene < 4 ítems y hay disponibles
                                    Rectangle {
                                        visible: cfgRowCard.rowType === "tiles" && cfgRowCard.itemsArr.length < SidePanelConfig.maxTilesPerRow && root.availableIds.length > 0
                                        height: 24
                                        implicitWidth: addHereRow.implicitWidth + 12
                                        radius: 6
                                        color: addHereMa.containsMouse ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.25) : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)

                                        RowLayout {
                                            id: addHereRow
                                            anchors.centerIn: parent
                                            spacing: 4
                                            Image {
                                                width: 11; height: 11
                                                source: Theme.iconsPath + "add.svg"; sourceSize: Qt.size(11, 11)
                                                layer.enabled: visible && !GamemodeService.gamemodeActive
                                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                                            }
                                            Text {
                                                text: I18n.t("config.sidepanel.add_here", "Agregar aquí")
                                                color: Theme.accent
                                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: true }
                                            }
                                        }

                                        MouseArea {
                                            id: addHereMa
                                            anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                            onClicked: root.openRowInsertPicker(cfgRowCard.rowIndex)
                                        }
                                    }

                                    // Subir fila
                                    Rectangle {
                                        width: 26; height: 24; radius: 6
                                        opacity: cfgRowCard.rowIndex > 0 ? 1.0 : 0.35
                                        color: mUpMa.containsMouse && cfgRowCard.rowIndex > 0 ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07)
                                        Image {
                                            anchors.centerIn: parent; width: 13; height: 13; rotation: 180
                                            source: Theme.iconsPath + "chevron-down.svg"; sourceSize: Qt.size(13, 13)
                                            layer.enabled: visible && !GamemodeService.gamemodeActive
                                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.text }
                                        }
                                        MouseArea {
                                            id: mUpMa
                                            anchors.fill: parent; enabled: cfgRowCard.rowIndex > 0; hoverEnabled: true; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: SidePanelConfig.moveRow(cfgRowCard.rowIndex, cfgRowCard.rowIndex - 1)
                                        }
                                    }

                                    // Bajar fila
                                    Rectangle {
                                        width: 26; height: 24; radius: 6
                                        opacity: cfgRowCard.rowIndex < (cfgRowCard.allRows.length - 1) ? 1.0 : 0.35
                                        color: mDnMa.containsMouse && cfgRowCard.rowIndex < (cfgRowCard.allRows.length - 1) ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07)
                                        Image {
                                            anchors.centerIn: parent; width: 13; height: 13
                                            source: Theme.iconsPath + "chevron-down.svg"; sourceSize: Qt.size(13, 13)
                                            layer.enabled: visible && !GamemodeService.gamemodeActive
                                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.text }
                                        }
                                        MouseArea {
                                            id: mDnMa
                                            anchors.fill: parent; enabled: cfgRowCard.rowIndex < (cfgRowCard.allRows.length - 1); hoverEnabled: true; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: SidePanelConfig.moveRow(cfgRowCard.rowIndex, cfgRowCard.rowIndex + 1)
                                        }
                                    }

                                    // Ocultar barra de volumen si es fila volume
                                    Rectangle {
                                        visible: cfgRowCard.rowType === "volume"
                                        width: 26; height: 24; radius: 6
                                        opacity: cfgRowCard.canRemoveItem ? 1.0 : 0.35
                                        color: mRmVolMa.containsMouse && cfgRowCard.canRemoveItem ? Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.22) : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.07)
                                        Image {
                                            anchors.centerIn: parent; width: 13; height: 13
                                            source: Theme.iconsPath + "delete.svg"; sourceSize: Qt.size(13, 13)
                                            layer.enabled: visible && !GamemodeService.gamemodeActive
                                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: (mRmVolMa.containsMouse && cfgRowCard.canRemoveItem) ? Theme.danger : Theme.text }
                                        }
                                        MouseArea {
                                            id: mRmVolMa
                                            anchors.fill: parent; enabled: cfgRowCard.canRemoveItem; hoverEnabled: true; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                            onClicked: SidePanelConfig.removeVolumeRow()
                                        }
                                    }
                                }

                                // Botones activos de la fila (automático 1..4)
                                RowLayout {
                                    visible: cfgRowCard.rowType === "tiles"
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Repeater {
                                        model: cfgRowCard.rowType === "tiles" ? cfgRowCard.itemsArr : []

                                        delegate: Rectangle {
                                            id: cfgSlot
                                            required property string modelData
                                            required property int index
                                            readonly property int itemIdx: index
                                            readonly property var spec: previewCatalog.getTileSpec(modelData)
                                            readonly property bool compactPreview: cfgRowCard.itemsArr.length >= 3

                                            Layout.fillWidth: true
                                            Layout.preferredWidth: 1
                                            height: 48
                                            radius: 12
                                            color: Theme.elevatedSurface(Theme.surface, 0.14, -0.10, 1.0)
                                            border.width: 1
                                            border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)

                                            RowLayout {
                                                anchors.fill: parent
                                                anchors.leftMargin: 10
                                                anchors.rightMargin: 8
                                                spacing: 6

                                                Image {
                                                    width: 16; height: 16
                                                    source: cfgSlot.spec ? cfgSlot.spec.iconSource : ""
                                                    sourceSize: Qt.size(16, 16)
                                                    fillMode: Image.PreserveAspectFit
                                                    layer.enabled: (!cfgSlot.spec || cfgSlot.spec.colorizeIcon !== false) && visible && !GamemodeService.gamemodeActive
                                                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.text }
                                                }

                                                Text {
                                                    visible: !cfgSlot.compactPreview
                                                    text: cfgSlot.spec ? cfgSlot.spec.title : cfgSlot.modelData
                                                    color: Theme.text
                                                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary; bold: true }
                                                    elide: Text.ElideRight
                                                    Layout.fillWidth: true
                                                }

                                                Item {
                                                    visible: cfgSlot.compactPreview
                                                    Layout.fillWidth: true
                                                }

                                                // Mover a izquierda
                                                Rectangle {
                                                    visible: cfgSlot.itemIdx > 0
                                                    width: 18; height: 18; radius: 6
                                                    color: mvLMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.16) : "transparent"
                                                    Image {
                                                        anchors.centerIn: parent; width: 11; height: 11
                                                        source: Theme.iconsPath + "chevron-left.svg"; sourceSize: Qt.size(11, 11)
                                                        layer.enabled: visible && !GamemodeService.gamemodeActive
                                                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                                                    }
                                                    MouseArea {
                                                        id: mvLMa
                                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onClicked: SidePanelConfig.moveGridTile(cfgRowCard.rowIndex, cfgSlot.itemIdx, cfgRowCard.rowIndex, cfgSlot.itemIdx - 1, false)
                                                    }
                                                }

                                                // Mover a derecha
                                                Rectangle {
                                                    visible: cfgSlot.itemIdx < (cfgRowCard.itemsArr.length - 1)
                                                    width: 18; height: 18; radius: 6
                                                    color: mvRMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.16) : "transparent"
                                                    Image {
                                                        anchors.centerIn: parent; width: 11; height: 11
                                                        source: Theme.iconsPath + "chevron-right.svg"; sourceSize: Qt.size(11, 11)
                                                        layer.enabled: visible && !GamemodeService.gamemodeActive
                                                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                                                    }
                                                    MouseArea {
                                                        id: mvRMa
                                                        anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                                        onClicked: SidePanelConfig.moveGridTile(cfgRowCard.rowIndex, cfgSlot.itemIdx, cfgRowCard.rowIndex, cfgSlot.itemIdx + 1, false)
                                                    }
                                                }

                                                // Quitar botón (bloqueado si es el último activo)
                                                Rectangle {
                                                    width: 18; height: 18; radius: 9
                                                    opacity: cfgRowCard.canRemoveItem ? 1.0 : 0.3
                                                    color: (clrSlotMa.containsMouse && cfgRowCard.canRemoveItem) ? Theme.danger : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.12)

                                                    Image {
                                                        anchors.centerIn: parent; width: 10; height: 10
                                                        source: Theme.iconsPath + "x.svg"; sourceSize: Qt.size(10, 10)
                                                        layer.enabled: visible && !GamemodeService.gamemodeActive
                                                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: (clrSlotMa.containsMouse && cfgRowCard.canRemoveItem) ? Theme.textOn(Theme.danger) : Theme.text }
                                                    }

                                                    MouseArea {
                                                        id: clrSlotMa
                                                        anchors.fill: parent; enabled: cfgRowCard.canRemoveItem; hoverEnabled: true
                                                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                                        onClicked: SidePanelConfig.removeGridTile(cfgRowCard.rowIndex, cfgSlot.itemIdx)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }

                                // Barra visual para la fila Volumen full-width
                                Rectangle {
                                    visible: cfgRowCard.rowType === "volume"
                                    Layout.fillWidth: true
                                    height: 44
                                    radius: 12
                                    color: Theme.elevatedSurface(Theme.surface, 0.14, -0.10, 1.0)

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 12
                                        spacing: 10

                                        Image {
                                            width: 16; height: 16
                                            source: Theme.iconsPath + "audio-volume-high.svg"
                                            sourceSize: Qt.size(16, 16)
                                            layer.enabled: visible && !GamemodeService.gamemodeActive
                                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                                        }

                                        Rectangle {
                                            Layout.fillWidth: true
                                            height: 6
                                            radius: 3
                                            color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.25)
                                            Rectangle {
                                                width: parent.width * 0.65
                                                height: parent.height
                                                radius: 3
                                                color: Theme.accent
                                            }
                                        }

                                        Image {
                                            width: 14; height: 14
                                            source: Theme.iconsPath + "chevron-right.svg"
                                            sourceSize: Qt.size(14, 14)
                                            layer.enabled: visible && !GamemodeService.gamemodeActive
                                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Acciones y lista de botones disponibles para agregar
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        SettingsHeader {
                            title: I18n.t("applets.quicksettings.available_buttons", "Botones disponibles")
                            Layout.fillWidth: true
                        }

                        SettingsActionButton {
                            visible: !SidePanelConfig.hasVolumeRow
                            text: "+ " + I18n.t("applets.quicksettings.volume_short", "Vol")
                            btnColor: Theme.accent
                            implicitHeight: 30
                            fontSize: Theme.fontSizeSmall
                            active: (SidePanelConfig.quickSettingsRows || []).length < SidePanelConfig.maxQuickRows
                            onClicked: SidePanelConfig.addVolumeRow()
                        }

                        SettingsActionButton {
                            text: I18n.t("config.sidepanel.reset_grid", "Restaurar grilla")
                            btnColor: Theme.warning
                            implicitHeight: 30
                            fontSize: Theme.fontSizeSmall
                            onClicked: SidePanelConfig.resetQuickSettingsLayout()
                        }
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        columnSpacing: 8
                        rowSpacing: 8
                        visible: root.availableIds.length > 0

                        Repeater {
                            model: root.availableIds

                            delegate: Rectangle {
                                id: availCard
                                required property string modelData
                                readonly property var spec: previewCatalog.getTileSpec(modelData)

                                Layout.fillWidth: true
                                Layout.preferredHeight: 42
                                radius: 12
                                color: availCardMa.containsMouse
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.18)
                                    : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                                border.width: 1
                                border.color: availCardMa.containsMouse
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.45)
                                    : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 8

                                    Image {
                                        width: 16; height: 16
                                        source: availCard.spec ? availCard.spec.iconSource : ""
                                        sourceSize: Qt.size(16, 16)
                                        fillMode: Image.PreserveAspectFit
                                        layer.enabled: (!availCard.spec || availCard.spec.colorizeIcon !== false) && visible && !GamemodeService.gamemodeActive
                                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.text }
                                    }

                                    Text {
                                        text: availCard.spec ? availCard.spec.title : availCard.modelData
                                        color: Theme.text
                                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary; bold: true }
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Image {
                                        width: 14; height: 14
                                        source: Theme.iconsPath + "add.svg"
                                        sourceSize: Qt.size(14, 14)
                                        layer.enabled: visible && !GamemodeService.gamemodeActive
                                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                                    }
                                }

                                MouseArea {
                                    id: availCardMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: SidePanelConfig.appendTileSmart(availCard.modelData)
                                }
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
                            text: "+ " + I18n.t("config.sidepanel.custom_new_btn", "Nuevo botón")
                            btnColor: Theme.accent
                            implicitHeight: 34
                            horizontalPadding: 16
                            fontSize: Theme.fontSizeBody
                            onClicked: customBtnModal.openNew()
                        }
                    }

                    // Estado vacío
                    Rectangle {
                        visible: (SidePanelConfig.customQuickButtons || []).length === 0
                        Layout.fillWidth: true
                        implicitHeight: 110
                        radius: 12
                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.03, 0.3)
                        border.width: 1
                        border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.08)

                        Column {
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
                                        layer.enabled: (modelData.colorizeIcon !== false) && visible && !GamemodeService.gamemodeActive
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
                                    text: I18n.t("common.actions.edit", "Editar")
                                    btnColor: Theme.accent
                                    implicitHeight: 30
                                    horizontalPadding: 12
                                    fontSize: Theme.fontSizeSmall
                                    onClicked: customBtnModal.openEdit(modelData)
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

    // Modal para insertar un botón disponible directamente en una fila específica
    Rectangle {
        anchors.fill: parent
        visible: root.insertPickerOpen
        z: 100
        color: "#CC050508"

        MouseArea {
            anchors.fill: parent
            onClicked: root.closeRowInsertPicker()
        }

        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width - 64, 460)
            height: Math.min(parent.height - 64, 400)
            radius: 16
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.02), 1.0)
            border.width: 1
            border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.14)

            MouseArea { anchors.fill: parent }

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 16
                spacing: 10

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: I18n.t("applets.quicksettings.pick_tile", "Elegir botón")
                        color: Theme.accent
                        font { family: Theme.fontFamilyDisplay; pixelSize: Theme.fontSizeTitle; bold: true }
                        Layout.fillWidth: true
                    }

                    SettingsActionButton {
                        text: I18n.t("common.actions.close", "Cerrar")
                        btnColor: Theme.muted
                        implicitHeight: 28
                        horizontalPadding: 12
                        fontSize: Theme.fontSizeSmall
                        onClicked: root.closeRowInsertPicker()
                    }
                }

                Flickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: width
                    contentHeight: modalPickGrid.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: CustomScrollBar { id: pickSb }

                    GridLayout {
                        id: modalPickGrid
                        width: parent.width - pickSb.reservedSpace
                        columns: 2
                        columnSpacing: 8
                        rowSpacing: 8

                        Repeater {
                            model: root.insertPickerOpen ? root.availableIds : []

                            delegate: Rectangle {
                                id: pickTileRect
                                required property string modelData
                                readonly property var spec: previewCatalog.getTileSpec(modelData)

                                Layout.fillWidth: true
                                Layout.preferredHeight: 38
                                radius: 10
                                color: pickTileMa.containsMouse
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                                    : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 8

                                    Image {
                                        width: 16; height: 16
                                        source: pickTileRect.spec ? pickTileRect.spec.iconSource : ""
                                        sourceSize: Qt.size(16, 16)
                                        fillMode: Image.PreserveAspectFit
                                        layer.enabled: (!pickTileRect.spec || pickTileRect.spec.colorizeIcon !== false) && visible && !GamemodeService.gamemodeActive
                                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.text }
                                    }

                                    Text {
                                        text: pickTileRect.spec ? pickTileRect.spec.title : pickTileRect.modelData
                                        color: Theme.text
                                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary; bold: true }
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }

                                MouseArea {
                                    id: pickTileMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        SidePanelConfig.insertTileInRow(root.insertTargetRow, 99, pickTileRect.modelData);
                                        root.closeRowInsertPicker();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // Modal creador/editor de botón personalizado
    SidePanelCustomButtonModal {
        id: customBtnModal
        contextMenu: sharedContextMenu
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
