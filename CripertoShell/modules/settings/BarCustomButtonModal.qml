import "."
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell
import CripertoShell 1.0

// BarCustomButtonModal.qml — Modal creador/editor de botones personalizados para la barra usando MorphModalShell.
MorphModalShell {
    id: modalRoot

    property string editingId: ""

    property string draftLabel: ""
    property string draftIcon: "terminal.svg"
    property bool draftColorize: true
    property bool draftShowLabel: true
    property bool previewActive: false
    property int iconSourceTab: 0 // 0 = tema (Theme.iconsPath), 1 = archivo personalizado
    property string iconSearchQuery: ""

    property string draftClickCmd: ""
    property string draftRightClickCmd: ""
    property string draftStatusCmd: ""
    property int draftIntervalSec: 5
    property bool attemptedSave: false

    signal saved(string buttonId)

    readonly property bool isValid: draftLabel.trim() !== "" && draftClickCmd.trim() !== ""
    readonly property bool openState: isShowing

    maxModalWidth: 560
    maxModalHeight: 600
    originIconName: ""

    onClosed: {
        iconSearchDebounce.stop();
        attemptedSave = false;
    }

    Component.onDestruction: iconSearchDebounce.stop()

    Timer {
        id: iconSearchDebounce
        interval: 80
        repeat: false
        onTriggered: modalRoot.iconSearchQuery = iconFilterInput.text
    }

    function resolvePreviewIcon(rawIcon) {
        var s = String(rawIcon || "").trim();
        if (!s) return Theme.iconsPath + "terminal.svg";
        if (s.indexOf("image://") === 0) return s;
        if (s.indexOf("file://") === 0) {
            var resolvedFile = ConfigIO.resolvePath(s.slice(7));
            return resolvedFile ? ("file://" + resolvedFile) : s;
        }
        if (s.indexOf("/") === 0 || s.indexOf("~/") === 0 || s.indexOf("$") === 0) {
            var resolved = ConfigIO.resolvePath(s);
            if (resolved.indexOf("file://") === 0) return resolved;
            return resolved ? ("file://" + resolved) : (Theme.iconsPath + "terminal.svg");
        }
        return Theme.iconsPath + s;
    }

    function openNew(originBtn) {
        editingId = "";
        draftLabel = "";
        draftIcon = "terminal.svg";
        draftColorize = true;
        draftShowLabel = true;
        previewActive = false;
        iconSourceTab = 0;
        iconSearchQuery = "";
        draftClickCmd = "";
        draftRightClickCmd = "";
        draftStatusCmd = "";
        draftIntervalSec = 5;
        attemptedSave = false;

        iconFilterInput.text = "";
        iconSearchDebounce.stop();
        modalRoot.openFrom(originBtn || null);
    }

    function openEdit(btnObj, originBtn) {
        if (!btnObj) { openNew(originBtn); return; }
        editingId = btnObj.id || "";
        draftLabel = btnObj.label || "";
        draftIcon = btnObj.icon || "terminal.svg";
        draftColorize = btnObj.colorizeIcon !== false;
        draftShowLabel = btnObj.showLabel !== false;
        previewActive = false;
        var isCustomPath = draftIcon.indexOf("/") >= 0 || draftIcon.indexOf("~/") === 0 || draftIcon.indexOf("file://") === 0 || draftIcon.indexOf("$") === 0;
        iconSourceTab = isCustomPath ? 1 : 0;
        iconSearchQuery = "";
        draftClickCmd = btnObj.onClickCommand || "";
        draftRightClickCmd = btnObj.onRightClickCommand || "";
        draftStatusCmd = btnObj.statusCommand || "";
        draftIntervalSec = (btnObj.statusIntervalSec !== undefined) ? btnObj.statusIntervalSec : 5;
        attemptedSave = false;

        iconFilterInput.text = "";
        iconSearchDebounce.stop();
        modalRoot.openFrom(originBtn || null);
    }

    FolderListModel {
        id: themeIconsModel
        folder: Theme.iconsPath
        nameFilters: ["*.svg"]
        showDirs: false
        sortField: FolderListModel.Name
    }

    readonly property var filteredThemeIcons: {
        var q = modalRoot.iconSearchQuery.toLowerCase().trim();
        var list = [];
        for (var i = 0; i < themeIconsModel.count; i++) {
            var fn = themeIconsModel.get(i, "fileName");
            if (!fn) continue;
            if (q === "" || fn.toLowerCase().indexOf(q) !== -1) {
                list.push(fn);
            }
        }
        return list;
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 22
        spacing: 12

        // Cabecera modal + preview interactivo del pill de barra
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            Text {
                text: modalRoot.editingId !== ""
                    ? I18n.t("config.bar.custom_modal_edit", "Editar botón de barra")
                    : I18n.t("config.bar.custom_modal_new", "Nuevo botón de barra")
                color: Theme.accent
                font { pixelSize: Theme.fontSizeTitle; bold: true; family: Theme.fontFamilyDisplay }
                Layout.fillWidth: true
                elide: Text.ElideRight
            }

            Rectangle {
                id: prevRect
                height: 32
                implicitWidth: Math.min(188, prevRow.implicitWidth + 20)
                radius: 10
                color: modalRoot.previewActive
                    ? Theme.accent
                    : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, prevMa.containsMouse ? 0.24 : 0.16)
                readonly property color prevFg: modalRoot.previewActive ? Theme.textOn(Theme.accent) : Theme.accent

                Behavior on color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: 150 }
                }

                RowLayout {
                    id: prevRow
                    anchors.centerIn: parent
                    spacing: 6
                    width: Math.min(parent.width - 16, implicitWidth)

                    Image {
                        width: 15; height: 15
                        source: modalRoot.resolvePreviewIcon(modalRoot.draftIcon)
                        sourceSize: Qt.size(15, 15)
                        fillMode: Image.PreserveAspectFit
                        layer.enabled: modalRoot.draftColorize && visible
                        layer.effect: MultiEffect { colorization: 1.0; colorizationColor: prevRect.prevFg }
                    }

                    Text {
                        visible: modalRoot.draftShowLabel
                        text: modalRoot.draftLabel.trim() !== "" ? modalRoot.draftLabel : I18n.t("config.sidepanel.custom_preview", "Vista previa")
                        color: prevRect.prevFg
                        font { family: Theme.fontFamily; pixelSize: Theme.fontSizeSmall; bold: true }
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                MouseArea {
                    id: prevMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: modalRoot.previewActive = !modalRoot.previewActive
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
            ScrollBar.vertical: CustomScrollBar { id: modalSb }

            ColumnLayout {
                id: formCol
                width: parent.width - modalSb.reservedSpace
                spacing: 12

                SettingsTextField {
                    title: I18n.t("config.sidepanel.custom_label", "Texto del botón")
                    placeholder: I18n.t("config.bar.custom_label_placeholder", "Ej: VPN, Tailscale, Captura...")
                    value: modalRoot.draftLabel
                    uppercaseTitle: false
                    contextMenu: modalRoot.contextMenu
                    onEdited: newValue => { modalRoot.draftLabel = newValue; }
                    onCommitted: newValue => { modalRoot.draftLabel = newValue; }
                }

                // Selector de ícono
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    SettingsSegmentedPicker {
                        title: I18n.t("config.sidepanel.custom_icon", "Ícono")
                        values: ["0", "1"]
                        labels: [
                            I18n.t("config.sidepanel.icon_theme_tab", "Íconos del tema"),
                            I18n.t("config.sidepanel.icon_file_tab", "Archivo personalizado")
                        ]
                        currentValue: String(modalRoot.iconSourceTab)
                        onSelected: value => { modalRoot.iconSourceTab = parseInt(value, 10) || 0; }
                    }

                    ColumnLayout {
                        visible: modalRoot.iconSourceTab === 0
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            Layout.fillWidth: true
                            height: 32
                            radius: 8
                            color: "transparent"
                            border.color: iconFilterInput.activeFocus
                                ? Theme.tint(Theme.accent, 0.55)
                                : Theme.tint(Theme.text, 0.12)
                            border.width: 1

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                Image {
                                    width: 14; height: 14
                                    source: Theme.iconsPath + "search.svg"
                                    sourceSize: Qt.size(14, 14)
                                    layer.enabled: visible
                                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                                }

                                TextInput {
                                    id: iconFilterInput
                                    Layout.fillWidth: true
                                    color: Theme.text
                                    font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamily }
                                    verticalAlignment: TextInput.AlignVCenter
                                    selectByMouse: true
                                    clip: true
                                    CustomTextCursor {}
                                    onTextChanged: iconSearchDebounce.restart()

                                    Text {
                                        text: I18n.t("config.sidepanel.icon_search_placeholder", "Filtrar íconos SVG (ej: shield, terminal, bolt)...")
                                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
                                        visible: parent.text === ""
                                        font: parent.font
                                        anchors.verticalCenter: parent.verticalCenter
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 112
                            radius: 10
                            color: "transparent"
                            border.color: Theme.tint(Theme.text, 0.08)
                            border.width: 1

                            GridView {
                                id: iconGrid
                                anchors.fill: parent
                                anchors.margins: 6
                                clip: true
                                cellWidth: 40
                                cellHeight: 40
                                model: modalRoot.filteredThemeIcons
                                ScrollBar.vertical: CustomScrollBar {}

                                delegate: Item {
                                    required property string modelData
                                    readonly property bool selected: modalRoot.draftIcon === modelData
                                    width: iconGrid.cellWidth
                                    height: iconGrid.cellHeight

                                    Rectangle {
                                        anchors.fill: parent
                                        anchors.margins: 3
                                        radius: 8
                                        color: selected
                                            ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.28)
                                            : (icoMa.containsMouse ? Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1) : "transparent")
                                        border.width: selected ? 1.5 : 0
                                        border.color: Theme.accent

                                        Image {
                                            anchors.centerIn: parent
                                            width: 18; height: 18
                                            source: Theme.iconsPath + modelData
                                            sourceSize: Qt.size(18, 18)
                                            layer.enabled: visible
                                            layer.effect: MultiEffect {
                                                colorization: 1.0
                                                colorizationColor: selected ? Theme.accent : Theme.text
                                            }
                                        }

                                        MouseArea {
                                            id: icoMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: modalRoot.draftIcon = modelData
                                        }
                                    }
                                }
                            }
                        }
                    }

                    PathPickerField {
                        visible: modalRoot.iconSourceTab === 1
                        isDirectory: false
                        filter: "*.svg *.png *.webp"
                        pickerTitle: I18n.t("config.sidepanel.pick_icon_file", "Seleccionar ícono SVG o PNG")
                        value: modalRoot.iconSourceTab === 1 ? modalRoot.draftIcon : ""
                        contextMenu: modalRoot.contextMenu
                        onValChanged: newVal => { modalRoot.draftIcon = newVal; }
                    }

                    SettingsRow {
                        title: I18n.t("config.sidepanel.colorize_icon", "Colorear ícono según el tema")
                        comment: I18n.t("config.sidepanel.colorize_icon_comment", "Desactivar para imágenes SVG/PNG a todo color.")
                        SettingsSwitch {
                            elastic: true
                            checked: modalRoot.draftColorize
                            onToggled: modalRoot.draftColorize = !modalRoot.draftColorize
                        }
                    }

                    SettingsRow {
                        title: I18n.t("config.bar.show_button_label", "Mostrar texto en la barra")
                        comment: I18n.t("config.bar.show_button_label_comment", "Desactivar para mostrar únicamente el ícono.")
                        SettingsSwitch {
                            elastic: true
                            checked: modalRoot.draftShowLabel
                            onToggled: modalRoot.draftShowLabel = !modalRoot.draftShowLabel
                        }
                    }
                }

                SettingsTextField {
                    title: I18n.t("config.sidepanel.custom_click_cmd", "Comando o script al hacer clic (bash)")
                    placeholder: "nmcli con up wg0"
                    value: modalRoot.draftClickCmd
                    uppercaseTitle: false
                    contextMenu: modalRoot.contextMenu
                    onEdited: newValue => { modalRoot.draftClickCmd = newValue; }
                    onCommitted: newValue => { modalRoot.draftClickCmd = newValue; }
                }

                SettingsTextField {
                    title: I18n.t("config.sidepanel.custom_right_click_cmd", "Comando con clic derecho (opcional)")
                    placeholder: "nmcli con down wg0"
                    value: modalRoot.draftRightClickCmd
                    uppercaseTitle: false
                    contextMenu: modalRoot.contextMenu
                    onEdited: newValue => { modalRoot.draftRightClickCmd = newValue; }
                    onCommitted: newValue => { modalRoot.draftRightClickCmd = newValue; }
                }

                SettingsTextField {
                    title: I18n.t("config.sidepanel.custom_status_cmd", "Comando de estado dinámico (opcional)")
                    placeholder: "pgrep -x openvpn >/dev/null"
                    value: modalRoot.draftStatusCmd
                    uppercaseTitle: false
                    contextMenu: modalRoot.contextMenu
                    onEdited: newValue => { modalRoot.draftStatusCmd = newValue; }
                    onCommitted: newValue => { modalRoot.draftStatusCmd = newValue; }
                }

                SettingsSpinBox {
                    visible: modalRoot.draftStatusCmd.trim() !== ""
                    title: I18n.t("config.bar.status_interval", "Intervalo de refresco")
                    comment: I18n.t("config.bar.status_interval_comment", "0 = solo al iniciar y después de hacer clic.")
                    minVal: 0
                    maxVal: 300
                    stepVal: 1
                    suffix: " s"
                    zeroText: I18n.t("config.bar.status_interval_zero", "Solo al clic")
                    value: modalRoot.draftIntervalSec
                    contextMenu: modalRoot.contextMenu
                    onValChanged: newVal => { modalRoot.draftIntervalSec = newVal; }
                }
            }
        }

        // Botones inferiores Guardar / Cancelar + aviso de validación inline
        RowLayout {
            Layout.fillWidth: true
            spacing: 10

            Text {
                visible: modalRoot.attemptedSave && !modalRoot.isValid
                text: I18n.t("config.sidepanel.custom_validation_error", "Completá el nombre y el comando al hacer clic.")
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
                    var savedId = BarStyleConfig.saveCustomButton({
                        id: modalRoot.editingId,
                        label: modalRoot.draftLabel.trim(),
                        icon: modalRoot.draftIcon.trim() || "terminal.svg",
                        colorizeIcon: modalRoot.draftColorize,
                        showLabel: modalRoot.draftShowLabel,
                        onClickCommand: modalRoot.draftClickCmd,
                        onRightClickCommand: modalRoot.draftRightClickCmd,
                        statusCommand: modalRoot.draftStatusCmd,
                        statusIntervalSec: modalRoot.draftIntervalSec
                    });
                    modalRoot.saved(savedId);
                    modalRoot.close();
                }
            }
        }
    }
}
