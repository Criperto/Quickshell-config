import "."
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0

// DockStackModal.qml — Modal creador/editor de Stacks del Dock (Carpeta o Grupo de Apps).
MorphModalShell {
    id: modalRoot

    property string editingId: ""
    property string draftType: "folder"
    property string draftLabel: ""
    property string draftIcon: "folder.svg"
    property string draftPath: "~"
    property var draftApps: []
    property string appSearchQuery: ""
    property bool attemptedSave: false

    signal saved(string stackId)

    readonly property bool isValid: draftLabel.trim() !== ""
        && (draftType === "folder" ? draftPath.trim() !== "" : draftApps.length > 0)

    readonly property var iconSuggestions: ["folder.svg", "download.svg", "apps.svg"]

    readonly property var filteredApps: {
        var list = AppService.apps || [];
        var q = modalRoot.appSearchQuery.trim().toLowerCase();
        if (q === "") return list;
        var out = [];
        for (var i = 0; i < list.length; i++) {
            var a = list[i];
            if (!a) continue;
            var name = String(a.name || "").toLowerCase();
            var idStr = String(a.id || "").toLowerCase();
            if (name.indexOf(q) !== -1 || idStr.indexOf(q) !== -1) {
                out.push(a);
            }
        }
        return out;
    }

    maxModalWidth: 560
    maxModalHeight: 600
    originIconName: ""

    onClosed: {
        searchDebounce.stop();
        attemptedSave = false;
    }

    Component.onDestruction: searchDebounce.stop()

    Timer {
        id: searchDebounce
        interval: 60
        repeat: false
        onTriggered: modalRoot.appSearchQuery = appSearchField.text
    }

    function isAppSelected(appId) {
        if (!appId) return false;
        return modalRoot.draftApps.indexOf(appId) !== -1;
    }

    function toggleApp(appId) {
        if (!appId) return;
        var arr = (modalRoot.draftApps || []).slice();
        var idx = arr.indexOf(appId);
        if (idx !== -1) arr.splice(idx, 1);
        else arr.push(appId);
        modalRoot.draftApps = arr;
    }

    function resolvePreviewIcon(rawIcon) {
        var s = String(rawIcon || "").trim();
        if (!s) return Theme.iconsPath + "folder.svg";
        if (s.indexOf("image://") === 0) return s;
        if (s.indexOf("file://") === 0) {
            var resolvedFile = ConfigIO.resolvePath(s.slice(7));
            return resolvedFile ? ("file://" + resolvedFile) : s;
        }
        if (s.indexOf("/") === 0 || s.indexOf("~/") === 0 || s.indexOf("$") === 0) {
            var resolved = ConfigIO.resolvePath(s);
            if (resolved.indexOf("file://") === 0) return resolved;
            return resolved ? ("file://" + resolved) : (Theme.iconsPath + "folder.svg");
        }
        return Theme.iconsPath + s;
    }

    function openNew(originBtn) {
        editingId = "";
        draftType = "folder";
        draftLabel = "";
        draftIcon = "folder.svg";
        draftPath = "~";
        draftApps = [];
        appSearchQuery = "";
        attemptedSave = false;
        appSearchField.text = "";
        searchDebounce.stop();
        modalRoot.openFrom(originBtn || null);
    }

    function openEdit(stackObj, originBtn) {
        if (!stackObj) { openNew(originBtn); return; }
        editingId = stackObj.id || "";
        draftType = (stackObj.type === "group") ? "group" : "folder";
        draftLabel = stackObj.label || "";
        draftIcon = stackObj.icon || (draftType === "group" ? "apps.svg" : "folder.svg");
        draftPath = stackObj.path || "~";
        draftApps = Array.isArray(stackObj.apps) ? stackObj.apps.slice() : [];
        appSearchQuery = "";
        attemptedSave = false;
        appSearchField.text = "";
        searchDebounce.stop();
        modalRoot.openFrom(originBtn || null);
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 22
        spacing: 12

        // Cabecera
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                text: modalRoot.editingId !== ""
                    ? I18n.t("config.dock.stack_modal_edit", "Editar Stack del Dock")
                    : I18n.t("config.dock.stack_modal_new", "Nuevo Stack del Dock")
                color: Theme.accent
                font { pixelSize: Theme.fontSizeTitle; bold: true; family: Theme.fontFamilyDisplay }
                Layout.fillWidth: true
                elide: Text.ElideRight
            }

            Rectangle {
                width: 34
                height: 34
                radius: 10
                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.16)

                Image {
                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    source: modalRoot.resolvePreviewIcon(modalRoot.draftIcon)
                    sourceSize: Qt.size(18, 18)
                    fillMode: Image.PreserveAspectFit
                    layer.enabled: visible
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: Theme.accent
                    }
                }
            }
        }

        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: formCol.implicitHeight + 8
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: CustomScrollBar { id: stackSb }

            ColumnLayout {
                id: formCol
                width: parent.width - stackSb.reservedSpace
                spacing: 12

                SettingsSegmentedPicker {
                    title: I18n.t("config.dock.stack_type", "Tipo de Stack")
                    values: ["folder", "group"]
                    labels: [
                        I18n.t("config.dock.stack_type_folder", "Carpeta"),
                        I18n.t("config.dock.stack_type_group", "Grupo de aplicaciones")
                    ]
                    currentValue: modalRoot.draftType
                    onSelected: value => {
                        var prevType = modalRoot.draftType;
                        modalRoot.draftType = value;
                        if (prevType !== value) {
                            if (value === "group" && modalRoot.draftIcon === "folder.svg")
                                modalRoot.draftIcon = "apps.svg";
                            else if (value === "folder" && modalRoot.draftIcon === "apps.svg")
                                modalRoot.draftIcon = "folder.svg";
                        }
                    }
                }

                SettingsTextField {
                    title: I18n.t("config.dock.stack_label", "Nombre")
                    placeholder: modalRoot.draftType === "folder"
                        ? I18n.t("config.dock.stack_label_folder_ph", "Ej: Descargas, Documentos...")
                        : I18n.t("config.dock.stack_label_group_ph", "Ej: Trabajo, Diseño, Juegos...")
                    value: modalRoot.draftLabel
                    uppercaseTitle: false
                    contextMenu: modalRoot.contextMenu
                    onEdited: newValue => { modalRoot.draftLabel = newValue; }
                    onCommitted: newValue => { modalRoot.draftLabel = newValue; }
                }

                // Campo de ícono + sugerencias rápidas
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    SettingsTextField {
                        title: I18n.t("config.dock.stack_icon", "Ícono (archivo en icons/)")
                        placeholder: "folder.svg"
                        value: modalRoot.draftIcon
                        uppercaseTitle: false
                        contextMenu: modalRoot.contextMenu
                        onEdited: newValue => { modalRoot.draftIcon = newValue; }
                        onCommitted: newValue => { modalRoot.draftIcon = newValue; }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: I18n.t("config.dock.stack_icon_suggestions", "Sugeridos:")
                            color: Theme.muted
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall }
                        }

                        Repeater {
                            model: modalRoot.iconSuggestions

                            delegate: Rectangle {
                                required property string modelData
                                readonly property bool activeChip: modalRoot.draftIcon === modelData
                                implicitWidth: chipRow.implicitWidth + 14
                                implicitHeight: 24
                                radius: 6
                                color: activeChip
                                    ? Theme.tint(Theme.accent, 0.22)
                                    : "transparent"
                                border.width: 1
                                border.color: activeChip
                                    ? Theme.accent
                                    : Theme.tint(Theme.text, 0.12)

                                RowLayout {
                                    id: chipRow
                                    anchors.centerIn: parent
                                    spacing: 5

                                    Image {
                                        width: 12; height: 12
                                        source: Theme.iconsPath + modelData
                                        sourceSize: Qt.size(12, 12)
                                        layer.enabled: visible
                                        layer.effect: MultiEffect {
                                            colorization: 1.0
                                            colorizationColor: activeChip ? Theme.accent : Theme.text
                                        }
                                    }

                                    Text {
                                        text: modelData
                                        color: activeChip ? Theme.accent : Theme.text
                                        font { family: Theme.fontFamilyMonospace; pixelSize: Theme.fontSizeSmall }
                                    }
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: modalRoot.draftIcon = modelData
                                }
                            }
                        }

                        Item { Layout.fillWidth: true }
                    }
                }

                // Vista para Carpeta
                PathPickerField {
                    visible: modalRoot.draftType === "folder"
                    title: I18n.t("config.dock.stack_folder_path", "Carpeta")
                    isDirectory: true
                    pickerTitle: I18n.t("config.dock.stack_pick_folder", "Seleccionar carpeta para el Stack")
                    value: modalRoot.draftPath
                    contextMenu: modalRoot.contextMenu
                    onValChanged: newVal => { modalRoot.draftPath = newVal; }
                }

                // Vista para Grupo de aplicaciones
                ColumnLayout {
                    visible: modalRoot.draftType === "group"
                    Layout.fillWidth: true
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            text: I18n.t("config.dock.stack_apps", "Aplicaciones del grupo")
                            color: Theme.text
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSubheading }
                            Layout.fillWidth: true
                        }
                        Text {
                            text: modalRoot.draftApps.length + " " + I18n.t("config.dock.stack_apps_selected", "seleccionadas")
                            color: Theme.accent
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: true }
                        }
                    }

                    QsSearchField {
                        id: appSearchField
                        Layout.fillWidth: true
                        placeholderText: I18n.t("config.dock.stack_search_apps", "Buscar aplicaciones...")
                        onTextChanged: searchDebounce.restart()
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 210
                        radius: 10
                        color: "transparent"
                        border.width: 1
                        border.color: Theme.tint(Theme.text, 0.08)

                        ListView {
                            id: appsList
                            anchors.fill: parent
                            anchors.margins: 6
                            clip: true
                            spacing: 4
                            model: modalRoot.filteredApps
                            ScrollBar.vertical: CustomScrollBar { id: appsSb }

                            delegate: Rectangle {
                                id: appRow
                                required property var modelData
                                readonly property string appId: (modelData && modelData.id) ? String(modelData.id) : ""
                                readonly property string appName: (modelData && modelData.name) ? String(modelData.name) : appId
                                readonly property bool selected: modalRoot.isAppSelected(appId)

                                width: appsList.width - appsSb.reservedSpace
                                height: 38
                                radius: 8
                                color: selected
                                    ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.14)
                                    : (appMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06) : "transparent")

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    spacing: 10

                                    AppIcon {
                                        Layout.preferredWidth: 22
                                        Layout.preferredHeight: 22
                                        width: 22
                                        height: 22
                                        appClass: appRow.appId
                                    }

                                    Text {
                                        text: appRow.appName
                                        color: Theme.text
                                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody }
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    SettingsSwitch {
                                        checked: appRow.selected
                                        onToggled: modalRoot.toggleApp(appRow.appId)
                                    }
                                }

                                MouseArea {
                                    id: appMa
                                    anchors.fill: parent
                                    anchors.rightMargin: 46
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: modalRoot.toggleApp(appRow.appId)
                                }
                            }
                        }
                    }
                }
            }
        }

        // Botones inferiores
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                visible: modalRoot.attemptedSave && !modalRoot.isValid
                text: modalRoot.draftType === "folder"
                    ? I18n.t("config.dock.stack_validation_folder", "Completá el nombre y la carpeta.")
                    : I18n.t("config.dock.stack_validation_group", "Completá el nombre y elegí al menos una app.")
                color: Theme.danger
                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: true }
                Layout.fillWidth: true
                elide: Text.ElideRight
            }

            Item {
                visible: !(modalRoot.attemptedSave && !modalRoot.isValid)
                Layout.fillWidth: true
            }

            SettingsActionButton {
                text: I18n.t("common.actions.cancel", "Cancelar")
                btnColor: Theme.color2
                implicitHeight: 34
                horizontalPadding: 20
                fontSize: Theme.fontSizeBody
                onClicked: modalRoot.close()
            }

            SettingsActionButton {
                text: I18n.t("common.actions.save", "Guardar")
                btnColor: Theme.accent
                implicitHeight: 34
                horizontalPadding: 24
                fontSize: Theme.fontSizeBody
                opacity: modalRoot.isValid ? 1.0 : 0.65
                onClicked: {
                    if (!modalRoot.isValid) {
                        modalRoot.attemptedSave = true;
                        return;
                    }
                    var payload = {
                        type: modalRoot.draftType,
                        label: modalRoot.draftLabel.trim(),
                        icon: modalRoot.draftIcon.trim() || (modalRoot.draftType === "group" ? "apps.svg" : "folder.svg"),
                        path: modalRoot.draftPath.trim() || "~",
                        apps: modalRoot.draftApps.slice()
                    };
                    var outId = modalRoot.editingId;
                    if (outId !== "") {
                        payload.id = outId;
                        DockConfig.updateStack(payload);
                    } else {
                        outId = DockConfig.addStack(payload);
                    }
                    modalRoot.saved(outId);
                    modalRoot.close();
                }
            }
        }
    }
}
