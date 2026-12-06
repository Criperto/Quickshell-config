import "displays"

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0

Item {
    id: root

    property string selectedName: ""
    property string _backupMonitorsLua: ""
    property string _backupWorkspacesLua: ""
    property string _backupProfilesJson: ""
    property bool confirmVisible: false
    property int confirmSeconds: 15

    function _findSelected() {
        for (var i = 0; i < DisplaysState.monitors.length; i++) {
            if (DisplaysState.monitors[i].name === root.selectedName)
                return DisplaysState.monitors[i];
        }
        return null;
    }

    function _selectFirstIfNeeded() {
        var mons = DisplaysState.monitors;
        if (mons.length === 0) {
            root.selectedName = "";
            return;
        }
        var found = false;
        for (var i = 0; i < mons.length; i++) {
            if (mons[i].name === root.selectedName) {
                found = true;
                break;
            }
        }
        if (!found)
            root.selectedName = mons[0].name;

        if (!topologyCanvas.hasAutoCentered && mons.length > 0)
            topologyCanvas.autoCenterCanvas();
    }

    function applyLive() {
        _backupMonitorsLua = DisplaysState.readMonitorsLua();
        _backupWorkspacesLua = DisplaysState.readWorkspacesLua();
        DisplaysState.applyAll();
        confirmStart();
    }

    function saveAndApply() {
        _backupMonitorsLua = DisplaysState.readMonitorsLua();
        _backupWorkspacesLua = DisplaysState.readWorkspacesLua();
        _backupProfilesJson = DisplaysState.readProfilesJson();
        confirmStart();
        DisplaysState.saveAndCommit();
    }

    function confirmKeep() {
        confirmVisible = false;
        DisplaysState.confirmPending = false;
        confirmTimer.stop();
        DisplaysState.refresh(true);
    }

    function confirmRevert() {
        if (_backupProfilesJson)
            DisplaysState.writeRawProfilesJson(_backupProfilesJson);
        if (_backupMonitorsLua)
            DisplaysState.writeRawMonitorsLua(_backupMonitorsLua);
        if (_backupWorkspacesLua)
            DisplaysState.writeRawWorkspacesLua(_backupWorkspacesLua);
        DisplaysState.reload();
        confirmVisible = false;
        DisplaysState.confirmPending = false;
        confirmTimer.stop();
        Qt.callLater(function() { DisplaysState.refresh(true); });
    }

    function confirmStart() {
        confirmSeconds = 15;
        confirmVisible = true;
        DisplaysState.confirmPending = true;
        confirmTimer.restart();
    }

    Component.onCompleted: {
        DisplaysState.checkLuaFilesExist();
        DisplaysState.refresh(true);
        Qt.callLater(_selectFirstIfNeeded);
    }

    Component.onDestruction: {
        confirmTimer.stop();
        if (DisplaysState.confirmPending)
            DisplaysState.confirmPending = false;
    }

    onVisibleChanged: {
        if (visible)
            DisplaysState.checkLuaFilesExist();
    }

    Connections {
        target: DisplaysState
        function onMonitorsLoaded() {
            root._selectFirstIfNeeded();
        }
    }

    Timer {
        id: confirmTimer
        interval: 1000
        repeat: true
        onTriggered: {
            root.confirmSeconds -= 1;
            if (root.confirmSeconds <= 0)
                root.confirmRevert();
        }
    }

    Item {
        id: displaysContentContainer
        anchors.fill: parent
        enabled: !DisplaysState.luaFilesMissing
        layer.enabled: DisplaysState.luaFilesMissing && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
            blur: 1.0
            blurMax: HyprlandConfig.quickshellBlurMax
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 6

            Flickable {
                id: scroll
                Layout.fillWidth: true
                Layout.fillHeight: true
                contentHeight: mainCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                interactive: !topologyCanvas.isDraggingMonitor && !topologyCanvas.isPanning
                ScrollBar.vertical: CustomScrollBar { id: vbar }

                ColumnLayout {
                    id: mainCol
                    x: 10
                    width: parent.width - 20 - vbar.reservedSpace
                    spacing: 8

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 2
                        Layout.bottomMargin: 4
                        spacing: 2

                        Text {
                            text: I18n.t("config.displays.title", "Pantallas")
                            color: Theme.text
                            font.pixelSize: 22
                            font.bold: true
                            font.family: Theme.fontFamilyDisplay
                        }

                        Text {
                            text: I18n.t("config.displays.subtitle", "Resolución, escala, posición y workspaces")
                            color: Theme.muted
                            font.pixelSize: 12
                            font.family: Theme.fontFamily
                        }
                    }

                    DisplayTopologyCanvas {
                        id: topologyCanvas
                        selectedName: root.selectedName
                        onMonitorSelected: (name) => root.selectedName = name
                    }

                    SettingsHeader {
                        centered: true; topSpacing: 4; bottomSpacing: 0; lineAlpha: 0.1
                        title: root._findSelected()
                            ? (I18n.t("config.displays.settings", "AJUSTES") + " — " + root._findSelected().name)
                            : I18n.t("config.displays.settings", "AJUSTES")
                    }

                    Loader {
                        Layout.fillWidth: true
                        active: root._findSelected() !== null
                        sourceComponent: DisplayMonitorForm {
                            selectedName: root.selectedName
                            isDraggingMonitor: topologyCanvas.isDraggingMonitor
                            liveDragX: topologyCanvas.liveDragX
                            liveDragY: topologyCanvas.liveDragY
                            contextMenu: sharedContextMenu
                        }
                    }

                    SettingsHeader {
                        centered: true; topSpacing: 4; bottomSpacing: 0; lineAlpha: 0.1
                        title: I18n.t("config.displays.gamma_section", "Brillo de Pantalla (Gamma)")
                    }

                    DisplayGammaSection {}

                    SettingsHeader {
                        centered: true; topSpacing: 4; bottomSpacing: 0; lineAlpha: 0.1
                        title: I18n.t("config.displays.blue_light", "Filtro de Luz Azul (Hyprsunset)")
                    }

                    DisplayHyprsunsetSection {
                        contextMenu: sharedContextMenu
                    }

                    DisplayWorkspacesSection {
                        selectedName: root.selectedName
                    }

                    Item { Layout.fillWidth: true; Layout.preferredHeight: 8 }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                spacing: 8

                Item { Layout.fillWidth: true }

                SettingsActionButton {
                    visible: DisplaysState.hasChanges
                    text: I18n.t("config.displays.cancel", "Cancelar")
                    iconSource: Theme.iconsPath + "x.svg"
                    iconSize: 13
                    btnColor: Theme.color2
                    implicitHeight: 34
                    fontSize: 12
                    horizontalPadding: 28
                    onClicked: DisplaysState.refresh(true)
                }

                SettingsActionButton {
                    text: I18n.t("config.displays.apply", "Aplicar")
                    btnColor: Theme.accent
                    implicitHeight: 34
                    fontSize: 13
                    horizontalPadding: 32
                    indicatorVisible: DisplaysState.hasChanges
                    opacity: DisplaysState.hasChanges ? 1.0 : 0.72
                    onClicked: root.saveAndApply()
                }
            }
        }
    }

    Item {
        anchors.fill: parent
        z: 200
        visible: DisplaysState.luaFilesMissing

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            hoverEnabled: true
            onWheel: (wheel) => { wheel.accepted = true; }
        }

        SettingsActionButton {
            anchors.centerIn: parent
            implicitHeight: 42
            fontSize: Theme.fontSizeBody + 1
            horizontalPadding: 28
            text: I18n.t("config.displays.generate_lua_files", "Generar archivos monitors.lua y workspaces.lua")
            btnColor: Theme.warning
            onClicked: DisplaysState.generateDefaultLuaFiles()
        }
    }

    DisplayConfirmOverlay {
        confirmVisible: root.confirmVisible
        confirmSeconds: root.confirmSeconds
        onKeepRequested: root.confirmKeep()
        onRevertRequested: root.confirmRevert()
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
