pragma Singleton
import QtQuick
import CripertoShell 1.0

QtObject {
    id: root

    readonly property var catalogList: [
        {
            type: "launcher_btn",
            componentUrl: "LauncherButtonWidget.qml",
            titleKey: "bar.widgets.launcher_btn",
            titleFallback: "Botón de Menú / Launcher",
            icon: "apps.svg",
            singletonAllowed: false,
            defaultConfig: { icon: "apps.svg", action: "general-menu", customCommand: "" },
            configSchema: [
                { key: "action", type: "enum", values: ["general-menu", "applauncher", "wlogout", "custom"], default: "general-menu",
                  labels: ["Menú General", "App Launcher", "Menú Sesión", "Comando"] , label: "Acción al clic" },
                { key: "icon", type: "string", default: "apps.svg", label: "Ícono (archivo en icons/)" },
                { key: "customCommand", type: "string", default: "", label: "Comando personalizado", showIf: "action:custom" }
            ]
        },
        {
            type: "media",
            componentUrl: "MediaWidget.qml",
            titleKey: "bar.widgets.media",
            titleFallback: "Reproductor Multimedia",
            icon: "library-music.svg",
            singletonAllowed: true,
            defaultConfig: { pillWidth: 150, showCover: true, showArtist: true },
            configSchema: [
                { key: "pillWidth", type: "int", min: 100, max: 280, default: 150, suffix: " px", label: "Ancho de píldora" },
                { key: "showCover", type: "bool", default: true, label: "Mostrar carátula de fondo" },
                { key: "showArtist", type: "bool", default: true, label: "Mostrar artista" }
            ]
        },
        {
            type: "workspaces",
            componentUrl: "WorkspacesWidget.qml",
            titleKey: "bar.widgets.workspaces",
            titleFallback: "Espacios de trabajo",
            icon: "tab.svg",
            singletonAllowed: true,
            defaultConfig: { style: "inherit", onlyOccupied: false },
            configSchema: [
                { key: "style", type: "enum", values: ["inherit", "pill", "dot", "line", "square"], default: "inherit",
                  labels: ["Global", "Píldora", "Puntos", "Línea", "Cuadrado"], label: "Estilo visual" },
                { key: "onlyOccupied", type: "bool", default: false, label: "Solo workspaces ocupados" }
            ]
        },
        {
            type: "active_window",
            componentUrl: "ActiveWindowWidget.qml",
            titleKey: "bar.widgets.active_window",
            titleFallback: "Ventana Activa",
            icon: "monitor.svg",
            singletonAllowed: false,
            defaultConfig: { showIcon: true, displayMode: "app_name", maxWidth: 220, fallbackText: "" },
            configSchema: [
                { key: "showIcon", type: "bool", default: true, label: "Mostrar ícono de app" },
                { key: "displayMode", type: "enum", values: ["app_name", "title", "app_and_title", "class"], default: "app_name",
                  labels: ["Nombre de app", "Título de ventana", "App · Título", "Clase"], label: "Texto mostrado" },
                { key: "maxWidth", type: "int", min: 100, max: 420, default: 220, suffix: " px", label: "Ancho máximo" },
                { key: "fallbackText", type: "string", default: "", label: "Texto cuando está vacío" }
            ]
        },
        {
            type: "clock",
            componentUrl: "ClockWidget.qml",
            titleKey: "bar.widgets.clock",
            titleFallback: "Reloj y Fecha",
            icon: "calendar.svg",
            singletonAllowed: false,
            defaultConfig: { use24Hour: true, showSeconds: false, showDate: false, dateFormat: "ddd d MMM", customFormat: "" },
            configSchema: [
                { key: "use24Hour", type: "bool", default: true, label: "Formato 24 horas" },
                { key: "showSeconds", type: "bool", default: false, label: "Mostrar segundos" },
                { key: "showDate", type: "bool", default: false, label: "Mostrar fecha junto a la hora" },
                { key: "dateFormat", type: "string", default: "ddd d MMM", label: "Formato de fecha (Qt)", showIf: "showDate" },
                { key: "customFormat", type: "string", default: "", label: "Formato completo personalizado (opcional)" }
            ]
        },
        {
            type: "weather",
            componentUrl: "WeatherPillWidget.qml",
            titleKey: "bar.widgets.weather",
            titleFallback: "Clima",
            icon: "weather/partly-cloudy-day.svg",
            singletonAllowed: false,
            defaultConfig: { showIcon: true, showCondition: false },
            configSchema: [
                { key: "showIcon", type: "bool", default: true, label: "Mostrar ícono del clima" },
                { key: "showCondition", type: "bool", default: false, label: "Mostrar texto de condición" }
            ]
        },
        {
            type: "sys_stats",
            componentUrl: "StatsPillWidget.qml",
            titleKey: "bar.widgets.sys_stats",
            titleFallback: "Monitor de Sistema",
            icon: "activity.svg",
            singletonAllowed: false,
            defaultConfig: {
                style: "inline",
                compactLabels: false,
                showCpu: true,
                showRam: true,
                showRamDetail: false,
                showTemp: false,
                showNetDown: false,
                showNetUp: false
            },
            configSchema: [
                { key: "style", type: "enum", values: ["inline", "pill", "tinted"], default: "inline",
                  labels: ["Sin píldora", "Píldora", "Tinte acento"], label: "Estilo visual" },
                { key: "compactLabels", type: "bool", default: false, label: "Etiquetas compactas" },
                { key: "showCpu", type: "bool", default: true, label: "Mostrar CPU (%)" },
                { key: "showRam", type: "bool", default: true, label: "Mostrar RAM (%)" },
                { key: "showRamDetail", type: "bool", default: false, label: "Mostrar RAM usada (GB)" },
                { key: "showTemp", type: "bool", default: false, label: "Mostrar temperatura (°C)" },
                { key: "showNetDown", type: "bool", default: false, label: "Red descarga (↓)" },
                { key: "showNetUp", type: "bool", default: false, label: "Red subida (↑)" }
            ]
        },
        {
            type: "kblayout",
            componentUrl: "KeyboardLayoutWidget.qml",
            titleKey: "bar.widgets.kblayout",
            titleFallback: "Distribución de Teclado",
            icon: "keyboard.svg",
            singletonAllowed: false,
            defaultConfig: { uppercase: true, showIcon: true },
            configSchema: [
                { key: "showIcon", type: "bool", default: true, label: "Mostrar ícono de teclado" },
                { key: "uppercase", type: "bool", default: true, label: "Código en mayúsculas" }
            ]
        },
        {
            type: "power_profile",
            componentUrl: "PowerProfileWidget.qml",
            titleKey: "bar.widgets.power_profile",
            titleFallback: "Perfil de Energía",
            icon: "balance.svg",
            singletonAllowed: false,
            defaultConfig: { showLabel: false },
            configSchema: [
                { key: "showLabel", type: "bool", default: false, label: "Mostrar nombre del perfil" }
            ]
        },
        {
            type: "status_cluster",
            componentUrl: "StatusCluster.qml",
            titleKey: "bar.widgets.status_cluster",
            titleFallback: "Cluster de Estado",
            icon: "notifications.svg",
            singletonAllowed: false,
            defaultConfig: {
                showNotif: true,
                showVolume: true,
                showBluetooth: true,
                showNetwork: true,
                itemOrder: ["notif", "volume", "bluetooth", "network"]
            },
            configSchema: [
                {
                    key: "itemOrder",
                    type: "ordered_toggle_list",
                    default: ["notif", "volume", "bluetooth", "network"],
                    label: "Íconos y orden",
                    items: [
                        { id: "notif",     toggleKey: "showNotif",     label: "Notificaciones", icon: "notifications.svg" },
                        { id: "volume",    toggleKey: "showVolume",    label: "Volumen",        icon: "audio-volume-high.svg" },
                        { id: "bluetooth", toggleKey: "showBluetooth", label: "Bluetooth",      icon: "bluetooth.svg" },
                        { id: "network",   toggleKey: "showNetwork",   label: "Red / Wi-Fi",    icon: "wifi-3.svg" }
                    ]
                }
            ]
        },
        {
            type: "battery",
            componentUrl: "BatteryPill.qml",
            titleKey: "bar.widgets.battery",
            titleFallback: "Batería",
            icon: "battery-full.svg",
            singletonAllowed: false,
            defaultConfig: { displayMode: "percentage" },
            configSchema: [
                { key: "displayMode", type: "enum", values: ["percentage", "health", "icon_pct"], default: "percentage",
                  labels: ["Porcentaje", "Salud / Carga", "Ícono + %"], label: "Modo de visualización" }
            ]
        },
        {
            type: "tray_btn",
            componentUrl: "TrayButtonWidget.qml",
            titleKey: "bar.widgets.tray_btn",
            titleFallback: "Botón Tray (SidePanel)",
            icon: "chevron-down.svg",
            singletonAllowed: false,
            defaultConfig: {},
            configSchema: []
        },
        {
            type: "inline_tray",
            componentUrl: "InlineTrayWidget.qml",
            titleKey: "bar.widgets.inline_tray",
            titleFallback: "Bandeja de Sistema Inline",
            icon: "devices.svg",
            singletonAllowed: false,
            defaultConfig: { maxIcons: 6, showOverflowBtn: true },
            configSchema: [
                { key: "maxIcons", type: "int", min: 1, max: 12, default: 6, label: "Máximo de íconos visibles" },
                { key: "showOverflowBtn", type: "bool", default: true, label: "Botón para abrir bandeja completa" }
            ]
        },
        {
            type: "recording",
            componentUrl: "RecordingPill.qml",
            titleKey: "bar.widgets.recording",
            titleFallback: "Píldora de Grabación",
            icon: "screen-record.svg",
            singletonAllowed: false,
            defaultConfig: {},
            configSchema: []
        },
        {
            type: "privacy",
            componentUrl: "PrivacyPill.qml",
            titleKey: "bar.widgets.privacy",
            titleFallback: "Píldora de Privacidad",
            icon: "shield.svg",
            singletonAllowed: false,
            defaultConfig: {},
            configSchema: []
        },
        {
            type: "spacer",
            componentUrl: "SpacerWidget.qml",
            titleKey: "bar.widgets.spacer",
            titleFallback: "Separador / Espaciador",
            icon: "adjust.svg",
            singletonAllowed: false,
            defaultConfig: { style: "space", size: 10 },
            configSchema: [
                { key: "style", type: "enum", values: ["space", "line", "dot"], default: "space",
                  labels: ["Espacio", "Línea", "Punto"], label: "Estilo" },
                { key: "size", type: "int", min: 4, max: 64, default: 10, suffix: " px", label: "Tamaño" }
            ]
        },
        {
            type: "custom_btn",
            componentUrl: "CustomBarButtonWidget.qml",
            titleKey: "bar.widgets.custom_btn",
            titleFallback: "Botón Personalizado",
            icon: "terminal.svg",
            singletonAllowed: false,
            defaultConfig: { buttonId: "" },
            configSchema: [
                { key: "buttonId", type: "string", default: "", label: "ID del botón personalizado" }
            ]
        },
        {
            type: "bar_osd",
            componentUrl: "BarOsdPill.qml",
            titleKey: "bar.widgets.bar_osd",
            titleFallback: "Indicador OSD",
            icon: "audio-volume-high.svg",
            singletonAllowed: true,
            defaultConfig: { visualMode: "workspaces_morph", showPercentage: true, sliderWidth: 200, maxWidth: 240 },
            configSchema: [
                { key: "visualMode", type: "enum", values: ["inherit", "workspaces_morph", "inline", "pill", "tinted"], default: "workspaces_morph",
                  labels: ["Global", "Estilo Morph", "Sin píldora", "Píldora", "Tinte acento"], label: "Estilo visual" },
                { key: "showPercentage", type: "bool", default: true, label: "Mostrar porcentaje" },
                { key: "sliderWidth", type: "int", min: 120, max: 300, default: 200, suffix: " px", label: "Ancho de barra deslizable" },
                { key: "maxWidth", type: "int", min: 120, max: 340, default: 240, suffix: " px", label: "Ancho máximo de texto" }
            ]
        }
    ]

    readonly property var widgetsByType: {
        var map = ({})
        for (var i = 0; i < catalogList.length; i++) {
            var item = catalogList[i]
            map[item.type] = item
        }
        return map
    }

    function get(type) {
        return widgetsByType[type] || null
    }

    function componentUrlFor(type) {
        var entry = widgetsByType[type]
        if (!entry) return ""
        return Qt.resolvedUrl(entry.componentUrl).toString()
    }

    function defaultConfigFor(type) {
        var entry = widgetsByType[type]
        if (!entry || !entry.defaultConfig) return ({})
        try {
            return JSON.parse(JSON.stringify(entry.defaultConfig))
        } catch (e) {
            return ({})
        }
    }

    function validTypeMap() {
        var map = ({})
        for (var i = 0; i < catalogList.length; i++) {
            map[catalogList[i].type] = true
        }
        return map
    }
}
