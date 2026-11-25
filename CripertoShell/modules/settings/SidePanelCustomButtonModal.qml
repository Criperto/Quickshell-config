import "."
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import CripertoShell 1.0

// SidePanelCustomButtonModal.qml — Modal creador/editor de botones personalizados usando MorphModalShell.
MorphModalShell {
    id: modalRoot

    property string editingId: ""

    property string draftLabel: ""
    property string draftIcon: "terminal.svg"
    property bool draftColorize: true
    property bool previewActive: false
    property int iconSourceTab: 0 // 0 = tema (Theme.iconsPath), 1 = archivo personalizado
    property string iconSearchQuery: ""

    property string draftClickCmd: ""
    property string draftRightClickCmd: ""
    property string draftStatusCmd: ""
    property string draftEvalMode: "auto"
    property int draftIntervalSec: 5

    // Resultado de la última prueba en vivo y aviso de validación
    property bool testRunning: false
    property var testResult: null
    property bool attemptedSave: false

    signal saved(string buttonId)

    readonly property bool isValid: draftLabel.trim() !== "" && draftClickCmd.trim() !== ""
    readonly property bool openState: isShowing

    maxModalWidth: 560
    maxModalHeight: 580
    originIconName: ""

    onClosed: {
        testRunning = false;
        attemptedSave = false;
    }

    function resolvePreviewIcon(rawIcon) {
        return SidePanelConfig.resolveCustomIcon(rawIcon);
    }

    function openNew(originBtn) {
        editingId = "";
        draftLabel = "";
        draftIcon = "terminal.svg";
        draftColorize = true;
        previewActive = false;
        iconSourceTab = 0;
        iconSearchQuery = "";
        draftClickCmd = "";
        draftRightClickCmd = "";
        draftStatusCmd = "";
        draftEvalMode = "auto";
        draftIntervalSec = 5;
        testRunning = false;
        testResult = null;
        attemptedSave = false;

        labelInput.text = "";
        iconFilterInput.text = "";
        clickCmdInput.text = "";
        rightCmdInput.text = "";
        statusCmdInput.text = "";
        modalRoot.openFrom(originBtn || null);
        Qt.callLater(function() { labelInput.forceActiveFocus(); });
    }

    function openEdit(btnObj, originBtn) {
        if (!btnObj) { openNew(originBtn); return; }
        editingId = btnObj.id || "";
        draftLabel = btnObj.label || "";
        draftIcon = btnObj.icon || "terminal.svg";
        draftColorize = btnObj.colorizeIcon !== false;
        previewActive = false;
        var isCustomPath = draftIcon.indexOf("/") >= 0 || draftIcon.indexOf("~/") === 0 || draftIcon.indexOf("file://") === 0 || draftIcon.indexOf("$") === 0;
        iconSourceTab = isCustomPath ? 1 : 0;
        iconSearchQuery = "";
        draftClickCmd = btnObj.onClickCommand || "";
        draftRightClickCmd = btnObj.onRightClickCommand || "";
        draftStatusCmd = btnObj.statusCommand || "";
        draftEvalMode = btnObj.statusEvalMode || "auto";
        draftIntervalSec = (btnObj.statusIntervalSec !== undefined) ? btnObj.statusIntervalSec : 5;
        testRunning = false;
        testResult = null;
        attemptedSave = false;

        labelInput.text = draftLabel;
        iconFilterInput.text = "";
        clickCmdInput.text = draftClickCmd;
        rightCmdInput.text = draftRightClickCmd;
        statusCmdInput.text = draftStatusCmd;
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

            // Cabecera modal + preview interactivo del tile
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Text {
                    text: modalRoot.editingId !== ""
                        ? I18n.t("config.sidepanel.custom_modal_edit", "Editar botón personalizado")
                        : I18n.t("config.sidepanel.custom_modal_new", "Nuevo botón personalizado")
                    color: Theme.accent
                    font { pixelSize: Theme.fontSizeTitle; bold: true; family: Theme.fontFamilyDisplay }
                    Layout.fillWidth: true
                }

                // Vista previa pill con estilo estándar accent (clic alterna estado de vista previa)
                Rectangle {
                    id: prevRect
                    height: 36
                    implicitWidth: Math.min(188, prevRow.implicitWidth + 24)
                    radius: 10
                    readonly property bool showActive: modalRoot.previewActive || !!(modalRoot.testResult && modalRoot.testResult.parsed && modalRoot.testResult.parsed.active)
                    color: showActive
                        ? Theme.accent
                        : Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, prevMa.containsMouse ? 0.24 : 0.16)
                    readonly property color prevFg: showActive ? Theme.textOn(Theme.accent) : Theme.accent

                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 150 }
                    }

                    RowLayout {
                        id: prevRow
                        anchors.centerIn: parent
                        spacing: 8
                        width: Math.min(parent.width - 20, implicitWidth)

                        Image {
                            width: 16; height: 16
                            source: modalRoot.resolvePreviewIcon(modalRoot.draftIcon)
                            sourceSize: Qt.size(16, 16)
                            fillMode: Image.PreserveAspectFit
                            layer.enabled: modalRoot.draftColorize && visible
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: prevRect.prevFg }
                        }

                        Text {
                            text: modalRoot.draftLabel.trim() !== "" ? modalRoot.draftLabel : I18n.t("config.sidepanel.custom_preview", "Vista previa")
                            color: prevRect.prevFg
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; bold: true }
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

                    // 1. Nombre / Etiqueta
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: I18n.t("config.sidepanel.custom_label", "Texto del botón")
                            color: Theme.muted
                            font { pixelSize: Theme.fontSizeSmall; family: Theme.fontFamily; bold: true }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 36
                            radius: 10
                            color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                            border.color: labelInput.activeFocus
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                            border.width: 1

                            TextInput {
                                id: labelInput
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                color: Theme.text
                                font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamily }
                                verticalAlignment: TextInput.AlignVCenter
                                selectByMouse: true
                                clip: true
                                CustomTextCursor {}
                                onTextChanged: modalRoot.draftLabel = text

                                Text {
                                    text: I18n.t("config.sidepanel.custom_label_placeholder", "Ej: VPN, Tailscale, Monitores...")
                                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
                                    visible: parent.text === ""
                                    font: parent.font
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.RightButton
                                    onClicked: mouse => {
                                        if (mouse.button === Qt.RightButton && modalRoot.contextMenu)
                                            modalRoot.contextMenu.open(parent);
                                    }
                                }
                            }
                        }
                    }

                    // 2. Selector de ícono (Tema o Archivo propio)
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Text {
                                text: I18n.t("config.sidepanel.custom_icon", "Ícono")
                                color: Theme.muted
                                font { pixelSize: Theme.fontSizeSmall; family: Theme.fontFamily; bold: true }
                                Layout.fillWidth: true
                            }

                            SettingsTabPill {
                                implicitHeight: 26
                                implicitWidth: 110
                                labelPixelSize: Theme.fontSizeSmall
                                label: I18n.t("config.sidepanel.icon_tab_theme", "Del tema")
                                active: modalRoot.iconSourceTab === 0
                                onClicked: modalRoot.iconSourceTab = 0
                            }

                            SettingsTabPill {
                                implicitHeight: 26
                                implicitWidth: 110
                                labelPixelSize: Theme.fontSizeSmall
                                label: I18n.t("config.sidepanel.icon_tab_file", "Archivo")
                                active: modalRoot.iconSourceTab === 1
                                onClicked: modalRoot.iconSourceTab = 1
                            }
                        }

                        // Sub-vista 0: Grilla buscable de SVGs del tema
                        ColumnLayout {
                            visible: modalRoot.iconSourceTab === 0
                            Layout.fillWidth: true
                            spacing: 6

                            Rectangle {
                                Layout.fillWidth: true
                                height: 32
                                radius: 8
                                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                                border.color: iconFilterInput.activeFocus
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                                border.width: 1

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    spacing: 6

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
                                        onTextChanged: modalRoot.iconSearchQuery = text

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
                                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.25)
                                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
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

                        // Sub-vista 1: Selector de archivo SVG/PNG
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
                    }

                    // 3. Comando al hacer clic (y clic derecho opcional)
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: I18n.t("config.sidepanel.custom_click_cmd", "Comando o script al hacer clic (bash)")
                            color: Theme.muted
                            font { pixelSize: Theme.fontSizeSmall; family: Theme.fontFamily; bold: true }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 36
                            radius: 10
                            color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                            border.color: clickCmdInput.activeFocus
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                            border.width: 1

                            TextInput {
                                id: clickCmdInput
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                color: Theme.text
                                font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamilyMonospace }
                                verticalAlignment: TextInput.AlignVCenter
                                selectByMouse: true; clip: true
                                CustomTextCursor {}
                                onTextChanged: modalRoot.draftClickCmd = text

                                Text {
                                    text: "ej: ~/scripts/toggle-vpn.sh  o  notify-send 'Hola'"
                                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
                                    visible: parent.text === ""
                                    font: parent.font
                                    anchors.verticalCenter: parent.verticalCenter
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.RightButton
                                    onClicked: mouse => {
                                        if (mouse.button === Qt.RightButton && modalRoot.contextMenu)
                                            modalRoot.contextMenu.open(parent);
                                    }
                                }
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: I18n.t("config.sidepanel.custom_right_cmd", "Comando clic derecho (opcional)")
                            color: Theme.muted
                            font { pixelSize: Theme.fontSizeSmall; family: Theme.fontFamily; bold: true }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 34
                            radius: 10
                            color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                            border.color: rightCmdInput.activeFocus
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                            border.width: 1

                            TextInput {
                                id: rightCmdInput
                                anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                color: Theme.text
                                font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamilyMonospace }
                                verticalAlignment: TextInput.AlignVCenter
                                selectByMouse: true; clip: true
                                CustomTextCursor {}
                                onTextChanged: modalRoot.draftRightClickCmd = text

                                Text {
                                    text: I18n.t("config.sidepanel.custom_right_placeholder", "Opcional (los botones propios no tienen submenú)")
                                    color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
                                    visible: parent.text === ""
                                    font: parent.font
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }
                    }

                    // 4. Script de estado (opcional) + Prueba en vivo
                    SettingsHeader {
                        title: I18n.t("config.sidepanel.custom_status_header", "Estado desde script (opcional)")
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: I18n.t("config.sidepanel.custom_status_cmd", "Script de estado (se ejecuta al abrir el panel y tras clicar)")
                            color: Theme.muted
                            font { pixelSize: Theme.fontSizeSmall; family: Theme.fontFamily; bold: true }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Rectangle {
                                Layout.fillWidth: true
                                height: 36
                                radius: 10
                                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                                border.color: statusCmdInput.activeFocus
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                                border.width: 1

                                TextInput {
                                    id: statusCmdInput
                                    anchors.fill: parent; anchors.leftMargin: 12; anchors.rightMargin: 12
                                    color: Theme.text
                                    font { pixelSize: Theme.fontSizeBodySecondary; family: Theme.fontFamilyMonospace }
                                    verticalAlignment: TextInput.AlignVCenter
                                    selectByMouse: true; clip: true
                                    CustomTextCursor {}
                                    onTextChanged: modalRoot.draftStatusCmd = text

                                    Text {
                                        text: "ej: pgrep -x openvpn >/dev/null  o  echo '{\"active\":true,\"subtitle\":\"US\"}'"
                                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
                                        visible: parent.text === ""
                                        font: parent.font
                                        anchors.verticalCenter: parent.verticalCenter
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.RightButton
                                        onClicked: mouse => {
                                            if (mouse.button === Qt.RightButton && modalRoot.contextMenu)
                                                modalRoot.contextMenu.open(parent);
                                        }
                                    }
                                }
                            }

                            SettingsActionButton {
                                text: modalRoot.testRunning
                                    ? I18n.t("common.states.testing", "Probando...")
                                    : I18n.t("config.sidepanel.test_script", "Probar")
                                btnColor: Theme.accent
                                implicitHeight: 36
                                horizontalPadding: 14
                                fontSize: Theme.fontSizeSmall
                                active: modalRoot.draftStatusCmd.trim() !== "" && !modalRoot.testRunning
                                onClicked: {
                                    modalRoot.testRunning = true;
                                    CustomQuickButtonService.testScript(modalRoot.draftStatusCmd, modalRoot.draftEvalMode, function(res) {
                                        if (!modalRoot) return;
                                        modalRoot.testRunning = false;
                                        modalRoot.testResult = res;
                                    });
                                }
                            }
                        }

                        // Caja de resultado de prueba
                        Rectangle {
                            visible: modalRoot.testResult !== null
                            Layout.fillWidth: true
                            implicitHeight: testResCol.implicitHeight + 14
                            radius: 10
                            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue, 0.35)
                            border.width: 1
                            border.color: (modalRoot.testResult && modalRoot.testResult.parsed && modalRoot.testResult.parsed.valid)
                                ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.35)
                                : Qt.rgba(Theme.danger.r, Theme.danger.g, Theme.danger.b, 0.45)

                            ColumnLayout {
                                id: testResCol
                                anchors { top: parent.top; left: parent.left; right: parent.right; margins: 7 }
                                spacing: 2

                                Text {
                                    text: modalRoot.testResult
                                        ? ("Exit: " + modalRoot.testResult.exitCode
                                            + "  |  Estado: " + (modalRoot.testResult.parsed.active ? "ACTIVO" : "INACTIVO")
                                            + (modalRoot.testResult.parsed.subtitle ? ("  |  Sub: " + modalRoot.testResult.parsed.subtitle) : ""))
                                        : ""
                                    color: (modalRoot.testResult && modalRoot.testResult.parsed && modalRoot.testResult.parsed.active) ? Theme.success : Theme.text
                                    font { family: Theme.fontFamilyMonospace; pixelSize: Theme.fontSizeSmall; bold: true }
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Text {
                                    visible: text !== ""
                                    text: modalRoot.testResult && modalRoot.testResult.stdout ? ("stdout: " + modalRoot.testResult.stdout.trim()) : ""
                                    color: Theme.muted
                                    font { family: Theme.fontFamilyMonospace; pixelSize: Theme.fontSizeSmall }
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Text {
                                    visible: text !== ""
                                    text: modalRoot.testResult && modalRoot.testResult.stderr ? ("stderr: " + modalRoot.testResult.stderr.trim()) : ""
                                    color: Theme.danger
                                    font { family: Theme.fontFamilyMonospace; pixelSize: Theme.fontSizeSmall }
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }
                            }
                        }
                    }

                    SettingsSegmentedPicker {
                        visible: modalRoot.draftStatusCmd.trim() !== ""
                        title: I18n.t("config.sidepanel.eval_mode", "Modo de lectura del estado")
                        comment: I18n.t("config.sidepanel.eval_mode_comment", "Auto detecta JSON, texto (true/1/on/active) o código de salida 0.")
                        values: ["auto", "exit_code", "stdout_text", "json"]
                        labels: [
                            I18n.t("config.sidepanel.eval_auto", "Auto"),
                            I18n.t("config.sidepanel.eval_exit", "Exit Code"),
                            I18n.t("config.sidepanel.eval_text", "Texto"),
                            "JSON"
                        ]
                        currentValue: modalRoot.draftEvalMode
                        onSelected: value => { modalRoot.draftEvalMode = value; }
                    }

                    SettingsSpinBox {
                        visible: modalRoot.draftStatusCmd.trim() !== ""
                        title: I18n.t("config.sidepanel.status_interval", "Intervalo de refresco (panel abierto)")
                        comment: I18n.t("config.sidepanel.status_interval_comment", "0 = solo al abrir el panel lateral y después de hacer clic.")
                        minVal: 0
                        maxVal: 300
                        stepVal: 1
                        suffix: " s"
                        zeroText: I18n.t("config.sidepanel.status_interval_zero", "Solo al abrir")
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
                    active: modalRoot.isValid
                    onClicked: {
                        if (!modalRoot.isValid) {
                            modalRoot.attemptedSave = true;
                            return;
                        }
                        var savedId = SidePanelConfig.upsertCustomButton({
                            id: modalRoot.editingId,
                            label: modalRoot.draftLabel.trim(),
                            icon: modalRoot.draftIcon.trim(),
                            colorizeIcon: modalRoot.draftColorize,
                            onClickCommand: modalRoot.draftClickCmd,
                            onRightClickCommand: modalRoot.draftRightClickCmd,
                            statusCommand: modalRoot.draftStatusCmd,
                            statusEvalMode: modalRoot.draftEvalMode,
                            statusIntervalSec: modalRoot.draftIntervalSec
                        });
                        modalRoot.saved(savedId);
                        modalRoot.close();
                    }
                }
            }
        }
}
