pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import CripertoShell 1.0
import "SidePanelQuickSettingsLogic.js" as QuickLogic

Singleton {
    id: root

    readonly property var schema: [
        {
            header: I18n.t("config.sidepanel.header_position", "Posición"),
            key: "position",
            type: "enum",
            default: "derecha",
            values: ["izquierda", "derecha"],
            labels: [
                I18n.t("config.sidepanel.position_left", "Izquierda"),
                I18n.t("config.sidepanel.position_right", "Derecha")
            ],
            label: I18n.t("config.sidepanel.position_title", "Posición del panel"),
            comment: I18n.t("config.sidepanel.position_comment", "Selecciona si el panel lateral se despliega desde el borde izquierdo o derecho de la pantalla.")
        },
        {
            header: I18n.t("config.sidepanel.header_appearance", "Apariencia"),
            key: "panelWidth",
            type: "int",
            min: 300,
            max: 600,
            default: 420,
            suffix: " px",
            label: I18n.t("config.sidepanel.panel_width", "Ancho del panel"),
            comment: I18n.t("config.sidepanel.panel_width_comment", "Ajusta el ancho del panel lateral en píxeles (300px a 600px).")
        },
        {
            key: "cornerRadius",
            type: "int",
            min: -1,
            max: 36,
            default: -1,
            syncFrom: "Hyprland",
            suffix: " px",
            label: I18n.t("config.sidepanel.corner_radius", "Radio de esquinas"),
            comment: I18n.t("config.sidepanel.corner_radius_comment", "Ajusta el redondeo del panel. Usa -1 para sincronizar dinámicamente con los bordes de ventana de Hyprland (o 0px a 36px).")
        },
        {
            key: "styleMode",
            type: "enum",
            default: "floating",
            values: ["normal", "floating"],
            labels: [
                I18n.t("config.sidepanel.style_mode_normal", "Pegado (Normal)"),
                I18n.t("config.sidepanel.style_mode_floating", "Con márgenes (Flotante)")
            ],
            label: I18n.t("config.sidepanel.style_mode_title", "Estilo del panel"),
            comment: I18n.t("config.sidepanel.style_mode_comment", "Elige si el panel lateral se muestra pegado al borde de pantalla o flotante con márgenes.")
        },
        {
            key: "customMargin",
            type: "int",
            min: -1,
            max: 40,
            default: -1,
            syncFrom: "Hyprland",
            showIf: "styleMode:floating",
            suffix: " px",
            label: I18n.t("config.sidepanel.custom_margin_title", "Margen del panel"),
            comment: I18n.t("config.sidepanel.custom_margin_comment", "Ajusta el margen alrededor del panel. Usa -1 para sincronizar dinámicamente con los gaps de ventanas de Hyprland (o 0px a 40px).")
        },
        {
            key: "bgOpacity",
            type: "int",
            min: 0,
            max: 100,
            default: 85,
            suffix: " %",
            label: I18n.t("config.sidepanel.bg_opacity", "Opacidad del fondo"),
            comment: I18n.t("config.sidepanel.bg_opacity_comment", "Ajusta la transparencia del fondo del panel lateral (0% a 100%).")
        },
        {
            header: I18n.t("config.sidepanel.header_behavior", "Comportamiento y Animación"),
            key: "animDuration",
            type: "int",
            min: 50,
            max: 1000,
            default: 280,
            suffix: " ms",
            label: I18n.t("config.sidepanel.anim_duration_title", "Duración de animación"),
            comment: I18n.t("config.sidepanel.anim_duration_comment", "Ajusta la duración y velocidad física de respuesta en milisegundos para el despliegue del panel.")
        },
        {
            header: I18n.t("config.sidepanel.header_tray", "Bandeja de Sistema"),
            key: "trayColumns",
            type: "enum",
            default: "4",
            values: ["3", "4", "5"],
            labels: [
                I18n.t("config.sidepanel.tray_cols_3", "3 Columns"),
                I18n.t("config.sidepanel.tray_cols_4", "4 Columns"),
                I18n.t("config.sidepanel.tray_cols_5", "5 Columns")
            ],
            label: I18n.t("config.sidepanel.tray_columns_title", "System Tray columns"),
            comment: I18n.t("config.sidepanel.tray_columns_comment", "Number of columns in the background applications grid.")
        },
        {
            key: "trayTileSize",
            type: "int",
            min: 36,
            max: 56,
            default: 44,
            suffix: " px",
            label: I18n.t("config.sidepanel.tray_tile_size_title", "Tamaño de casilla del Tray"),
            comment: I18n.t("config.sidepanel.tray_tile_size_comment", "Tamaño cuadrado de los íconos de la bandeja de sistema (36px a 56px).")
        },
        {
            header: I18n.t("config.sidepanel.header_calendar", "Calendario"),
            key: "firstDayOfWeek",
            type: "enum",
            default: "monday",
            values: ["monday", "sunday"],
            labels: [
                I18n.t("config.sidepanel.first_day_monday", "Lunes"),
                I18n.t("config.sidepanel.first_day_sunday", "Domingo")
            ],
            label: I18n.t("config.sidepanel.first_day_title", "Primer día de la semana"),
            comment: I18n.t("config.sidepanel.first_day_comment", "Elige si la semana comienza en Lunes o Domingo en el calendario.")
        },
        {
            header: I18n.t("config.sidepanel.header_weather", "Clima en Calendario"),
            key: "showWeatherHeader",
            type: "bool",
            default: true,
            label: I18n.t("config.sidepanel.show_weather_header", "Clima actual en cabecera"),
            comment: I18n.t("config.sidepanel.show_weather_header_comment", "Muestra la temperatura y condición actual junto al reloj digital.")
        },
        {
            key: "showWeatherForecast",
            type: "bool",
            default: true,
            label: I18n.t("config.sidepanel.show_weather_forecast", "Pronóstico semanal"),
            comment: I18n.t("config.sidepanel.show_weather_forecast_comment", "Muestra la lista de pronóstico del tiempo de 7 días debajo del calendario.")
        },
        {
            key: "customQuickButtonsJson",
            type: "string",
            internal: true,
            default: "[]",
            label: "Botones personalizados (JSON)"
        },
        {
            key: "quickSettingsRowsJson",
            type: "string",
            internal: true,
            default: JSON.stringify(QuickLogic.defaultRows()),
            label: "Grilla de Ajustes Rápidos (JSON)"
        }
    ]

    property string position: "derecha"
    property int panelWidth: 420
    property int cornerRadius: -1
    property string styleMode: "floating"
    property int customMargin: -1
    property int bgOpacity: 85
    property int animDuration: 280
    property string trayColumns: "4"
    property int trayTileSize: 44
    property string firstDayOfWeek: "monday"
    property bool showWeatherHeader: true
    property bool showWeatherForecast: true
    property string customQuickButtonsJson: "[]"
    property string quickSettingsRowsJson: JSON.stringify(QuickLogic.defaultRows())

    readonly property int maxQuickRows: QuickLogic.MAX_ROWS
    readonly property int maxTilesPerRow: QuickLogic.MAX_TILES_PER_ROW
    readonly property int totalGridCols: QuickLogic.TOTAL_GRID_COLS
    readonly property int minTileSpan: QuickLogic.MIN_TILE_SPAN
    property var customQuickButtons: []
    property var _customButtonByIdMap: ({})
    property var quickSettingsRows: QuickLogic.defaultRows()
    readonly property bool hasVolumeRow: QuickLogic.hasVolumeRow(quickSettingsRows)
    readonly property bool hasBrightnessRow: QuickLogic.hasBrightnessRow(quickSettingsRows)
    readonly property bool hasDndTile: QuickLogic.hasTile(quickSettingsRows, "dnd")
    readonly property int activeItemsCount: QuickLogic.countActiveItems(quickSettingsRows)

    // Física SpringAnimation estable del sistema (sin divergencia en masa ni rebote excesivo)
    readonly property real tileSpring: 10.0
    readonly property real tileDamping: 0.65
    readonly property real tileMass: 1.0
    readonly property real tileEpsilon: 0.25

    function toJsArray(val) {
        return QuickLogic.asArray(val);
    }

    function isStandardDefaultRows(rowsInput) {
        return QuickLogic.isStandardDefaultRows(rowsInput);
    }

    function defaultRowsNoWireless() {
        return QuickLogic.defaultRowsNoWireless();
    }

    function computeResizedRowSpans(items, rawSpans, tileIdx, desiredSpan, rawSpanScale) {
        return QuickLogic.computeResizedRowSpans(items, rawSpans, tileIdx, desiredSpan, rawSpanScale);
    }

    function normalizeRowSpans(itemCount, rawSpans, rawSpanScale) {
        return QuickLogic.normalizeRowSpans(itemCount, rawSpans, rawSpanScale);
    }

    function snapResizeSpan(rawUnits, currentSpan, minSpan, maxSpan) {
        return QuickLogic.snapResizeSpan(rawUnits, currentSpan, minSpan, maxSpan);
    }

    function resolveCustomIcon(iconStr) {
        return QuickLogic.resolveIconUrl(iconStr, Theme.iconsPath, ConfigIO.resolvePath);
    }

    function _syncParsedQuickSettings() {
        var btns = QuickLogic.normalizeCustomButtons(root.customQuickButtonsJson);
        var btnMap = {};
        for (var i = 0; i < btns.length; i++) {
            if (btns[i] && btns[i].id) {
                btnMap[btns[i].id] = btns[i];
            }
        }
        var validIds = QuickLogic.buildValidTileIdMap(btns);
        var rows = QuickLogic.normalizeRows(root.quickSettingsRowsJson, validIds);
        root._customButtonByIdMap = btnMap;
        root.customQuickButtons = btns;
        root.quickSettingsRows = rows;
    }

    onCustomQuickButtonsJsonChanged: _syncParsedQuickSettings()
    onQuickSettingsRowsJsonChanged: _syncParsedQuickSettings()

    Component.onCompleted: _syncParsedQuickSettings()

    function _commitRows(nextRows) {
        root._initialLayoutPending = false;
        var validIds = QuickLogic.buildValidTileIdMap(root.customQuickButtons);
        var norm = QuickLogic.normalizeRows(nextRows, validIds);
        var nextJson = JSON.stringify(norm);
        if (root.quickSettingsRowsJson !== nextJson) {
            root.quickSettingsRowsJson = nextJson;
        }
    }

    function _commitCustomButtons(nextBtns) {
        var norm = QuickLogic.normalizeCustomButtons(nextBtns);
        var nextJson = JSON.stringify(norm);
        if (root.customQuickButtonsJson !== nextJson) {
            root.customQuickButtonsJson = nextJson;
        }
    }

    function addSliderRow(sliderType, atIndex) {
        var validIds = QuickLogic.buildValidTileIdMap(root.customQuickButtons);
        _commitRows(QuickLogic.addSliderRow(root.quickSettingsRows, sliderType, atIndex, validIds));
    }

    function removeSliderRow(sliderType) {
        var validIds = QuickLogic.buildValidTileIdMap(root.customQuickButtons);
        _commitRows(QuickLogic.removeSliderRow(root.quickSettingsRows, sliderType, validIds));
    }

    function addVolumeRow(atIndex) {
        addSliderRow("volume", atIndex);
    }

    function removeVolumeRow() {
        removeSliderRow("volume");
    }

    function addBrightnessRow(atIndex) {
        addSliderRow("brightness", atIndex);
    }

    function removeBrightnessRow() {
        removeSliderRow("brightness");
    }

    function moveRow(fromIdx, toIdx) {
        var validIds = QuickLogic.buildValidTileIdMap(root.customQuickButtons);
        _commitRows(QuickLogic.moveRow(root.quickSettingsRows, fromIdx, toIdx, validIds));
    }

    function insertTileInRow(rowIdx, slotIdx, tileId) {
        var validIds = QuickLogic.buildValidTileIdMap(root.customQuickButtons);
        _commitRows(QuickLogic.insertTileAt(root.quickSettingsRows, rowIdx, slotIdx, tileId, validIds));
    }

    function insertNewRowWithTile(atRowIdx, tileId) {
        var validIds = QuickLogic.buildValidTileIdMap(root.customQuickButtons);
        _commitRows(QuickLogic.insertNewRowWithTile(root.quickSettingsRows, atRowIdx, tileId, validIds));
    }

    function appendTileSmart(tileId) {
        var validIds = QuickLogic.buildValidTileIdMap(root.customQuickButtons);
        _commitRows(QuickLogic.appendTileSmart(root.quickSettingsRows, tileId, validIds));
    }

    function moveGridTile(fromRow, fromIdx, toRow, toIdx, asNewRow) {
        var validIds = QuickLogic.buildValidTileIdMap(root.customQuickButtons);
        _commitRows(QuickLogic.moveGridTile(root.quickSettingsRows, fromRow, fromIdx, toRow, toIdx, !!asNewRow, validIds));
    }

    function removeGridTile(rowIdx, itemIdx) {
        var validIds = QuickLogic.buildValidTileIdMap(root.customQuickButtons);
        _commitRows(QuickLogic.removeGridTile(root.quickSettingsRows, rowIdx, itemIdx, validIds));
    }

    function setRowSpans(rowIdx, nextSpans) {
        var validIds = QuickLogic.buildValidTileIdMap(root.customQuickButtons);
        _commitRows(QuickLogic.setRowSpans(root.quickSettingsRows, rowIdx, nextSpans, validIds));
    }

    function availableTileIds(allIds) {
        return QuickLogic.getAvailableTileIds(root.quickSettingsRows, allIds);
    }

    property bool _initialLayoutPending: false

    Timer {
        id: initialHardwareCheckTimer
        interval: 1500
        repeat: false
        onTriggered: {
            if (!root._initialLayoutPending) return;
            root._initialLayoutPending = false;
            if (QuickLogic.isStandardDefaultRows(root.quickSettingsRows) && !root.hasWirelessHardware()) {
                root.resetQuickSettingsLayout();
            }
        }
    }

    function hasWirelessHardware() {
        return WifiState.wifiAvailable || BluetoothState.available || (Bluetooth.defaultAdapter !== null);
    }

    function resolveDefaultRows() {
        return hasWirelessHardware() ? QuickLogic.defaultRows() : QuickLogic.defaultRowsNoWireless();
    }

    function onInitialConfigCreated() {
        root._initialLayoutPending = true;
        initialHardwareCheckTimer.restart();
    }

    function resetQuickSettingsLayout() {
        root._initialLayoutPending = false;
        var nextJson = JSON.stringify(resolveDefaultRows());
        if (root.quickSettingsRowsJson !== nextJson) {
            root.quickSettingsRowsJson = nextJson;
        }
    }

    function upsertCustomButton(rawBtn) {
        var current = (root.customQuickButtons || []).slice();
        var incoming = QuickLogic.normalizeCustomButton(rawBtn, current.length);
        var replaced = false;
        for (var i = 0; i < current.length; i++) {
            if (current[i] && current[i].id === incoming.id) {
                current[i] = incoming;
                replaced = true;
                break;
            }
        }
        if (!replaced) {
            current.push(incoming);
        }
        _commitCustomButtons(current);
        return incoming.id;
    }

    function deleteCustomButton(btnId) {
        if (!btnId) return;
        var current = (root.customQuickButtons || []).slice();
        var filtered = [];
        for (var i = 0; i < current.length; i++) {
            if (current[i] && current[i].id !== btnId) {
                filtered.push(current[i]);
            }
        }
        _commitCustomButtons(filtered);
        var validIds = QuickLogic.buildValidTileIdMap(filtered);
        _commitRows(QuickLogic.removeTileIdEverywhere(root.quickSettingsRows, btnId, validIds));
    }

    function customButtonById(btnId) {
        if (!btnId) return null;
        return root._customButtonByIdMap[String(btnId)] || null;
    }

    readonly property int effectiveCornerRadius: {
        if (cornerRadius === -1) {
            return HyprlandConfig.rounding
        }
        return Math.max(0, cornerRadius)
    }

    readonly property string effectiveStyleMode: GamemodeService.gamemodeActive ? "normal" : styleMode

    readonly property int effectiveMargin: {
        if (GamemodeService.gamemodeActive) return 0
        if (effectiveStyleMode !== "floating") return 0
        if (customMargin === -1) {
            return HyprlandConfig.gapsOut
        }
        return Math.max(0, customMargin)
    }

    readonly property real effectiveBgOpacity: GamemodeService.gamemodeActive ? 1.0 : (bgOpacity / 100.0)

    readonly property real springDamping: 0.42

    readonly property real lateralSpring: {
        var d = Math.max(20, animDuration)
        return 15.0 * Math.pow(280 / d, 2)
    }

    readonly property real lateralDamping: 0.84

    readonly property real lateralMass: 0.75

    function postApply(raw) {
        if (raw && ("quickSettingsRowsJson" in raw) && !QuickLogic.isStandardDefaultRows(root.quickSettingsRows)) {
            root._initialLayoutPending = false;
        }
        if (raw && raw.animationSpeed && !("animDuration" in raw)) {
            if (raw.animationSpeed === "fast") animDuration = 180
            else if (raw.animationSpeed === "smooth") animDuration = 420
            else animDuration = 280
        }
        _syncParsedQuickSettings();
    }

    // Señales y Métodos de Control Unidireccional
    signal requestOpenWithSubmenu(string name, string param)
    signal requestToggle()
    signal requestWlogout()

    // Estado runtime compartido entre SidePanel y NotificationOsd (no persistido)
    property bool runtimePanelOpen: false
    property bool runtimeTrayMenuOpen: false
    property string runtimePanelScreen: ""
    property bool runtimeNotifsObscured: false
    property int runtimeOsdX: 0
    property int runtimeOsdY: 0
    property int runtimeOsdW: 0
    property int runtimeOsdH: 0

    function openWithSubmenu(name, param) {
        requestOpenWithSubmenu(name || "", param || "")
    }

    function toggle() {
        requestToggle()
    }

    function triggerWlogout() {
        requestWlogout()
    }

    ConfigBinder { target: root; configName: "sidepanel" }

    Component.onDestruction: {
        initialHardwareCheckTimer.stop()
    }
}
