// WeatherConfig.qml — Singleton de configuración persistente para el módulo de Clima.
//
// Lee y escribe ~/.config/quickshell/config/weather.conf vía ConfigBinder.
// Soporta hot-reload reactivo con watchChanges.

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Singleton {
    id: root

    // ── Schema declarativo (para ConfigBinder, ConfigIO y SchemaForm) ──────────
    readonly property var schema: [
        { header: I18n.t("config.weather.header_general", "General"),
          key: "enabled", type: "bool", default: true,
          label: I18n.t("config.weather.enabled", "Servicio de clima habilitado"),
          comment: I18n.t("config.weather.enabled_comment", "Habilita la sincronización y visualización del clima") },
        
        { header: I18n.t("config.weather.header_location", "Ubicación"),
          key: "autoLocation", type: "bool", default: true,
          label: I18n.t("config.weather.auto_location", "Ubicación automática por IP"),
          comment: I18n.t("config.weather.auto_location_comment", "Detecta tu ciudad automáticamente usando geolocalización por red") },
        { key: "cityName", type: "string", default: "Buenos Aires",
          label: I18n.t("config.weather.city_name", "Ciudad"),
          comment: I18n.t("config.weather.city_name_comment", "Nombre de la ciudad seleccionada") },
        { key: "countryCode", type: "string", default: "AR",
          label: I18n.t("config.weather.country_code", "Código de país"),
          comment: I18n.t("config.weather.country_code_comment", "Código de país (ej: AR, ES, US, MX)") },
        { key: "latitude", type: "float", min: -90.0, max: 90.0, default: -34.6037,
          label: I18n.t("config.weather.latitude", "Latitud"),
          comment: I18n.t("config.weather.latitude_comment", "Coordenada de latitud decimal") },
        { key: "longitude", type: "float", min: -180.0, max: 180.0, default: -58.3816,
          label: I18n.t("config.weather.longitude", "Longitud"),
          comment: I18n.t("config.weather.longitude_comment", "Coordenada de longitud decimal") },

        { header: I18n.t("config.weather.header_units", "Unidades"),
          key: "tempUnit", type: "enum", default: "celsius",
          values: ["celsius", "fahrenheit"],
          labels: [I18n.t("config.weather.unit_celsius", "Celsius (°C)"), I18n.t("config.weather.unit_fahrenheit", "Fahrenheit (°F)")],
          label: I18n.t("config.weather.temp_unit", "Unidad de temperatura"),
          comment: I18n.t("config.weather.temp_unit_comment", "Escala de temperatura empleada en los widgets") },
        { key: "windUnit", type: "enum", default: "kmh",
          values: ["kmh", "ms", "mph", "knots"],
          labels: ["km/h", "m/s", "mph", "nudos"],
          label: I18n.t("config.weather.wind_unit", "Unidad de viento"),
          comment: I18n.t("config.weather.wind_unit_comment", "Unidad de medida para la velocidad del viento") },

        { header: I18n.t("config.weather.header_behavior", "Frecuencia y Rendimiento"),
          key: "refreshInterval", type: "int", min: 10, max: 180, default: 30,
          suffix: " min",
          label: I18n.t("config.weather.refresh_interval", "Intervalo de actualización"),
          comment: I18n.t("config.weather.refresh_interval_comment", "Frecuencia con la que se consultan nuevos datos meteorológicos") },

        { header: I18n.t("config.weather.header_display", "Visualización"),
          key: "showInBar", type: "bool", default: false,
          label: I18n.t("config.weather.show_in_bar", "Mostrar en la barra superior"),
          comment: I18n.t("config.weather.show_in_bar_comment", "Muestra temperatura e icono en la barra principal") },
        { key: "showInSidePanel", type: "bool", default: true,
          label: I18n.t("config.weather.show_in_sidepanel", "Mostrar en el panel lateral"),
          comment: I18n.t("config.weather.show_in_sidepanel_comment", "Habilita la sección de pronóstico en el panel lateral") },
        { key: "showInLockscreen", type: "bool", default: true,
          label: I18n.t("config.weather.show_in_lockscreen", "Mostrar en la pantalla de bloqueo"),
          comment: I18n.t("config.weather.show_in_lockscreen_comment", "Muestra el clima actual en el Lockscreen") },
        { key: "useColoredIcons", type: "bool", default: true,
          label: I18n.t("config.weather.use_colored_icons", "Iconos meteorológicos en color"),
          comment: I18n.t("config.weather.use_colored_icons_comment", "Muestra iconos ilustrados a todo color en lugar del estilo monocromático") },
        { key: "weatherAlerts", type: "bool", default: false,
          label: I18n.t("config.weather.weather_alerts", "Notificaciones de clima severo"),
          comment: I18n.t("config.weather.weather_alerts_comment", "Muestra alertas OSD ante tormentas o temperaturas extremas") }
    ]

    // ── Properties reactivas tunables ─────────────────────────────────────────
    property bool   enabled: true
    property bool   autoLocation: true
    property string cityName: "Buenos Aires"
    property string countryCode: "AR"
    property real   latitude: -34.6037
    property real   longitude: -58.3816
    property string tempUnit: "celsius"
    property string windUnit: "kmh"
    property int    refreshInterval: 30
    property bool   useColoredIcons: true
    property bool   showInBar: false
    property bool   showInSidePanel: true
    property bool   showInLockscreen: true
    property bool   weatherAlerts: false

    ConfigBinder { target: root; configName: "weather" }
}
