import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import CripertoShell 1.0

ColumnLayout {
    id: wsSection

    property string selectedName: ""
    property bool expanded: false

    Layout.fillWidth: true
    spacing: 4

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: 6
        spacing: 8

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
        }

        Rectangle {
            radius: 6
            color: wsToggleMA.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : "transparent"
            implicitWidth: wsToggleRow.implicitWidth + 14
            implicitHeight: 22

            RowLayout {
                id: wsToggleRow
                anchors.centerIn: parent
                spacing: 4

                Text {
                    text: I18n.t("config.displays.workspaces", "WORKSPACES")
                    color: Theme.muted
                    font.pixelSize: 9
                    font.bold: true
                    font.capitalization: Font.AllUppercase
                    font.letterSpacing: 1.5
                    font.family: Theme.fontFamily
                }

                Image {
                    width: 12; height: 12
                    source: Theme.iconsPath + "chevron-down.svg"
                    sourceSize: Qt.size(12, 12)
                    rotation: wsSection.expanded ? 180 : 0
                    layer.enabled: true
                    Behavior on rotation {
                        enabled: Theme.animationsEnabled
                        NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
                    }
                    layer.effect: MultiEffect { colorization: 1; colorizationColor: Theme.muted }
                }
            }

            MouseArea {
                id: wsToggleMA
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: wsSection.expanded = !wsSection.expanded
            }

            Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 120 } }
        }

        Rectangle {
            Layout.fillWidth: true
            height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
        }
    }

    Item {
        id: wsWrapper
        Layout.fillWidth: true
        implicitHeight: wsSection.expanded ? wsContent.implicitHeight : 0
        clip: true

        Behavior on implicitHeight {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }

        ColumnLayout {
            id: wsContent
            width: parent.width
            spacing: 4

            Repeater {
                model: DisplaysState.workspaceRules.length

                delegate: ColumnLayout {
                    id: wsDelegate
                    required property int index
                    readonly property int wsIndex: index
                    property bool detailsOpen: false
                    readonly property var wsRule: {
                        var v = DisplaysState.workspacesVersion;
                        return DisplaysState.workspaceRules[index] ?? {
                            "id": index + 1, "monitor": "", "isDefault": false,
                            "persistent": false, "onCreatedEmpty": "", "defaultName": "",
                            "borderOverride": 0, "borderSize": -1, "gapsIn": -1, "gapsOut": -1
                        };
                    }

                    Layout.fillWidth: true
                    spacing: 4

                    RowLayout {
                        id: wsRow
                        readonly property int wsIndex: wsDelegate.wsIndex
                        readonly property var wsRule: wsDelegate.wsRule

                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: "WS " + wsRow.wsRule.id
                            color: Theme.text
                            font.pixelSize: 12
                            font.bold: true
                            font.family: Theme.fontFamily
                            Layout.preferredWidth: 50
                        }

                        Rectangle {
                            id: wsEnumContainer
                            readonly property var wsMonitorValues: {
                                var vals = [];
                                for (var i = 0; i < DisplaysState.monitorNames.length; i++) vals.push(DisplaysState.monitorNames[i]);
                                var curMon = wsRow.wsRule.monitor || "";
                                if (curMon && vals.indexOf(curMon) < 0) vals.push(curMon);
                                vals.push("");
                                return vals;
                            }
                            readonly property var wsMonitorLabels: {
                                var lbls = [];
                                for (var i = 0; i < wsMonitorValues.length - 1; i++) {
                                    var v = wsMonitorValues[i];
                                    lbls.push(v === "FALLBACK" ? "Fallback" : v);
                                }
                                lbls.push(I18n.t("config.displays.none", "ninguno"));
                                return lbls;
                            }
                            property var segmentRefs: []
                            readonly property int activeIndex: {
                                var v = DisplaysState.workspacesVersion;
                                return wsMonitorValues.indexOf(wsRow.wsRule.monitor || "");
                            }
                            property bool isLoaded: false

                            Layout.fillWidth: true
                            implicitHeight: 32
                            radius: 10
                            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.35)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                            border.width: 1
                            clip: true

                            Component.onCompleted: Qt.callLater(function() { wsEnumContainer.isLoaded = true; })

                            Rectangle {
                                readonly property var activeRef: wsEnumContainer.segmentRefs[wsEnumContainer.activeIndex] ?? null
                                property real idealX: activeRef ? activeRef.x + wsEnumRow.x : 2
                                property real idealWidth: activeRef ? activeRef.width : 0
                                readonly property real leftBound: 2
                                readonly property real rightBound: Math.max(leftBound, parent ? parent.width - 2 : 2)
                                readonly property real visualLeft: Math.max(leftBound, idealX)
                                readonly property real visualRight: Math.min(rightBound, idealX + idealWidth)

                                height: parent.height - 4
                                radius: 8
                                anchors.verticalCenter: parent.verticalCenter
                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                                border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                                border.width: 1
                                x: visualLeft
                                width: Math.max(0, visualRight - visualLeft)

                                Behavior on idealX {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && wsEnumContainer.isLoaded
                                    SpringAnimation { spring: 8.5; damping: 0.90; mass: 0.45; epsilon: 0.35 }
                                }
                                Behavior on idealWidth {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && wsEnumContainer.isLoaded
                                    SpringAnimation { spring: 8.5; damping: 0.90; mass: 0.45; epsilon: 0.35 }
                                }
                            }

                            RowLayout {
                                id: wsEnumRow
                                z: 1
                                anchors.fill: parent
                                anchors.margins: 2
                                spacing: 4

                                Repeater {
                                    model: wsEnumContainer.wsMonitorValues
                                    delegate: Rectangle {
                                        id: wsSegBtn
                                        required property var modelData
                                        required property int index
                                        readonly property bool selected: {
                                            var v = DisplaysState.workspacesVersion;
                                            return (wsRow.wsRule.monitor || "") === modelData;
                                        }

                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        color: "transparent"
                                        Component.onCompleted: {
                                            var refs = wsEnumContainer.segmentRefs.slice();
                                            refs[index] = wsSegBtn;
                                            wsEnumContainer.segmentRefs = refs;
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            text: wsEnumContainer.wsMonitorLabels[index] || modelData
                                            color: wsSegBtn.selected ? Theme.accent : Theme.muted
                                            font { pixelSize: 10; bold: wsSegBtn.selected; family: Theme.fontFamily }
                                            Behavior on color { enabled: Theme.animationsEnabled; ColorAnimation { duration: 120 } }
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: DisplaysState.setWorkspaceRule(wsRow.wsIndex, "monitor", modelData)
                                        }
                                    }
                                }
                            }
                        }

                        RowLayout {
                            spacing: 4
                            Rectangle {
                                width: 16; height: 16; radius: 4
                                color: {
                                    var v = DisplaysState.workspacesVersion;
                                    return wsRow.wsRule.isDefault ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1);
                                }
                                border.color: {
                                    var v = DisplaysState.workspacesVersion;
                                    return wsRow.wsRule.isDefault ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.3);
                                }
                                border.width: 1

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: DisplaysState.setWorkspaceRule(wsRow.wsIndex, "isDefault", !wsRow.wsRule.isDefault)
                                }

                                Text {
                                    font.family: Theme.fontFamily
                                    visible: {
                                        var v = DisplaysState.workspacesVersion;
                                        return wsRow.wsRule.isDefault;
                                    }
                                    anchors.centerIn: parent
                                    text: "✓"
                                    color: Theme.surface
                                    font.pixelSize: 11
                                    font.bold: true
                                }
                            }

                            Text {
                                text: I18n.t("config.displays.default", "default")
                                color: Theme.muted; font.pixelSize: 10; font.family: Theme.fontFamily
                            }
                        }

                        Rectangle {
                            implicitWidth: wsAdvTxt.implicitWidth + 16
                            implicitHeight: 26
                            radius: 6
                            color: wsDelegate.detailsOpen ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.2) : (wsAdvHov.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.05))
                            border.color: wsDelegate.detailsOpen ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                            border.width: 1

                            HoverHandler { id: wsAdvHov }

                            Text {
                                id: wsAdvTxt
                                anchors.centerIn: parent
                                text: (wsDelegate.detailsOpen ? "▲ " : "▼ ") + I18n.t("config.displays.ws_advanced", "Ajustes")
                                color: wsDelegate.detailsOpen ? Theme.accent : Theme.muted
                                font.pixelSize: 10
                                font.bold: wsDelegate.detailsOpen
                                font.family: Theme.fontFamily
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: wsDelegate.detailsOpen = !wsDelegate.detailsOpen
                            }
                        }
                    }

                    Item {
                        Layout.fillWidth: true
                        implicitHeight: wsDelegate.detailsOpen ? wsSubCard.implicitHeight : 0
                        clip: true

                        Behavior on implicitHeight {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                        }

                        Rectangle {
                            id: wsSubCard
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.leftMargin: 20
                            anchors.rightMargin: 4
                            implicitHeight: wsSubCol.implicitHeight + 16
                            radius: 8
                            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.02, 0.7)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                            border.width: 1

                            ColumnLayout {
                                id: wsSubCol
                                anchors.fill: parent
                                anchors.margins: 10
                                spacing: 8

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 12

                                    RowLayout {
                                        spacing: 6
                                        Rectangle {
                                            width: 32; height: 18; radius: 9
                                            color: wsDelegate.wsRule.persistent ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.8) : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.35)
                                            Rectangle {
                                                width: 12; height: 12; radius: 6
                                                color: Theme.text
                                                anchors.verticalCenter: parent.verticalCenter
                                                x: wsDelegate.wsRule.persistent ? parent.width - width - 3 : 3
                                                Behavior on x {
                                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                                    NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
                                                }
                                            }
                                            MouseArea {
                                                anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                onClicked: DisplaysState.setWorkspaceRule(wsDelegate.wsIndex, "persistent", !wsDelegate.wsRule.persistent)
                                            }
                                        }
                                        Text {
                                            text: I18n.t("config.displays.ws_persistent", "Persistente")
                                            color: Theme.text; font.pixelSize: 11; font.family: Theme.fontFamily
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6
                                        Text {
                                            text: I18n.t("config.displays.ws_default_name", "Nombre") + ":"
                                            color: Theme.muted; font.pixelSize: 11; font.family: Theme.fontFamily
                                        }
                                        Rectangle {
                                            Layout.fillWidth: true; Layout.preferredHeight: 26; radius: 6
                                            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                            border.color: wsNameInput.activeFocus ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                                            border.width: 1
                                            TextInput {
                                                id: wsNameInput
                                                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                                                verticalAlignment: TextInput.AlignVCenter
                                                font.pixelSize: 11; font.family: Theme.fontFamily; color: Theme.text
                                                text: wsDelegate.wsRule.defaultName || ""
                                                CustomTextCursor {}
                                                onTextEdited: DisplaysState.setWorkspaceRule(wsDelegate.wsIndex, "defaultName", text)
                                            }
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6
                                    Text {
                                        text: I18n.t("config.displays.ws_on_created", "Comando al abrir") + ":"
                                        color: Theme.muted; font.pixelSize: 11; font.family: Theme.fontFamily
                                    }
                                    Rectangle {
                                        Layout.fillWidth: true; Layout.preferredHeight: 26; radius: 6
                                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                        border.color: wsCmdInput.activeFocus ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                                        border.width: 1
                                        TextInput {
                                            id: wsCmdInput
                                            anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                                            verticalAlignment: TextInput.AlignVCenter
                                            font.pixelSize: 11; font.family: Theme.fontFamily; color: Theme.text
                                            text: wsDelegate.wsRule.onCreatedEmpty || ""
                                            CustomTextCursor {}
                                            onTextEdited: DisplaysState.setWorkspaceRule(wsDelegate.wsIndex, "onCreatedEmpty", text)
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 12

                                    RowLayout {
                                        spacing: 6
                                        Text {
                                            text: I18n.t("config.displays.ws_border_override", "Borde") + ":"
                                            color: Theme.muted; font.pixelSize: 11; font.family: Theme.fontFamily
                                        }
                                        Rectangle {
                                            implicitWidth: 160; implicitHeight: 24; radius: 6
                                            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.05, 0.35)
                                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                                            border.width: 1

                                            RowLayout {
                                                anchors.fill: parent; spacing: 2; anchors.margins: 2
                                                Repeater {
                                                    model: [
                                                        { val: 0, lbl: I18n.t("config.displays.ws_border_global", "Global") },
                                                        { val: 1, lbl: I18n.t("config.displays.ws_border_on", "Borde") },
                                                        { val: 2, lbl: I18n.t("config.displays.ws_border_off", "Sin") }
                                                    ]
                                                    delegate: Rectangle {
                                                        required property var modelData
                                                        readonly property bool active: (wsDelegate.wsRule.borderOverride || 0) === modelData.val
                                                        Layout.fillWidth: true; Layout.fillHeight: true; radius: 4
                                                        color: active ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22) : "transparent"
                                                        Text {
                                                            anchors.centerIn: parent; text: parent.modelData.lbl
                                                            color: parent.active ? Theme.accent : Theme.muted
                                                            font.pixelSize: 10; font.bold: parent.active; font.family: Theme.fontFamily
                                                        }
                                                        MouseArea {
                                                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                                            onClicked: DisplaysState.setWorkspaceRule(wsDelegate.wsIndex, "borderOverride", parent.modelData.val)
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    RowLayout {
                                        spacing: 4
                                        Text { text: "Gaps (In/Out):"; color: Theme.muted; font.pixelSize: 11; font.family: Theme.fontFamily }

                                        Repeater {
                                            model: [
                                                { key: "gapsIn",  val: wsDelegate.wsRule.gapsIn },
                                                { key: "gapsOut", val: wsDelegate.wsRule.gapsOut }
                                            ]
                                            delegate: Rectangle {
                                                required property var modelData
                                                implicitWidth: 44; implicitHeight: 24; radius: 6
                                                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                                                border.color: gapIn.activeFocus ? Theme.accent : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                                                border.width: 1
                                                TextInput {
                                                    id: gapIn
                                                    anchors.fill: parent
                                                    horizontalAlignment: TextInput.AlignHCenter
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    font.pixelSize: 11; font.family: Theme.fontFamily; color: Theme.text
                                                    text: (parent.modelData.val >= 0) ? String(parent.modelData.val) : ""
                                                    CustomTextCursor {}
                                                    onTextEdited: {
                                                        var n = text.trim() === "" ? -1 : parseInt(text, 10);
                                                        DisplaysState.setWorkspaceRule(wsDelegate.wsIndex, parent.modelData.key, isNaN(n) ? -1 : n);
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: 6
                spacing: 8

                SettingsActionButton {
                    Layout.fillWidth: true
                    implicitHeight: 28
                    fontSize: 11
                    text: "+ " + I18n.t("config.displays.add_workspace", "Agregar Workspace")
                    btnColor: Theme.accent
                    onClicked: DisplaysState.addWorkspace(wsSection.selectedName || "")
                }

                SettingsActionButton {
                    Layout.preferredWidth: 140
                    implicitHeight: 28
                    fontSize: 11
                    visible: DisplaysState.workspaceRules.length > 1
                    text: "- " + I18n.t("config.displays.remove_workspace", "Quitar último")
                    btnColor: Theme.danger
                    onClicked: DisplaysState.removeWorkspace()
                }
            }
        }
    }
}
