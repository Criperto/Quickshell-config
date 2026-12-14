// WeatherService.qml — Singleton de backend meteorológico para Quickshell.
//
// Características:
//   • Consulta reactiva de Open-Meteo API (sin API Key, libre y preciso).
//   • Detección automática de ubicación por IP mediante ip-api.com.
//   • Búsqueda de ciudades mediante Geocoding API de Open-Meteo.
//   • Mapeo estricto de códigos WMO 4677 a los 30 iconos SVG de icons/weather/.
//   • Caché atómico en disco (~/.cache/quickshell/weather.json) para carga instantánea 0ms.
//   • Temporizador periódico con pausa automática en modo juego (GamemodeService).

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Singleton {
    id: root

    // Control de servicio y dependencias
    readonly property bool enabled: WeatherConfig.enabled && !GamemodeService.gamemodeActive
    readonly property string cachePath: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/quickshell/weather.json"

    // Estado público reactivo
    property bool   isLoading: false
    property string statusMsg: I18n.t("common.states.ready", "Ready")
    property string lastUpdated: "--:--"
    property var    _lastPayload: null
    property bool   _lastFromCache: false
    property bool   _suppressConfigRefresh: false
    property bool   _destroyed: false
    property var    _activeXhrs: []

    function _trackXhr(xhr) {
        _activeXhrs.push(xhr);
    }

    function _untrackXhr(xhr) {
        var idx = _activeXhrs.indexOf(xhr);
        if (idx >= 0) _activeXhrs.splice(idx, 1);
    }

    // Datos de ubicación
    property string cityName: WeatherConfig.cityName
    property string countryCode: WeatherConfig.countryCode
    property real   latitude: WeatherConfig.latitude
    property real   longitude: WeatherConfig.longitude

    // Clima Actual
    property real   currentTemp: 20.0
    property real   feelsLike: 20.0
    property real   tempMin: 15.0
    property real   tempMax: 25.0
    property int    weatherCode: 0
    property bool   isDay: true
    property string conditionText: I18n.t("weather.conditions.clear", "Clear")
    property string iconName: "sunny.svg"
    readonly property string iconPath: Theme.iconsPath + "weather/" + (WeatherConfig.useColoredIcons ? "colored/" : "") + iconName
    readonly property string iconMonochromePath: Theme.iconsPath + "weather/" + iconName
    property int    humidity: 50
    property real   windSpeed: 10.0
    property int    precipProb: 0
    property real   uvIndex: 5.0

    // Pronósticos
    property var    hourlyForecast: [] // [{ time: "15:00", temp: 22, code: 0, isDay: true, icon: "sunny.svg", pop: 0 }, ...]
    property var    dailyForecast: []  // [{ day: "Today", min: 15, max: 25, code: 0, icon: "sunny.svg", desc: "Clear", pop: 0 }, ...]

    // Mapeo WMO -> Icono SVG y Descripción Localizada
    function mapWmo(code, isDaytime) {
        var icon = isDaytime ? "sunny.svg" : "nightlight.svg";
        var desc = isDaytime ? I18n.t("weather.conditions.clear_day", "Clear sky") : I18n.t("weather.conditions.clear_night", "Clear night");

        switch (code) {
            case 0:
                icon = isDaytime ? "sunny.svg" : "nightlight.svg";
                desc = isDaytime ? I18n.t("weather.conditions.clear_day", "Clear sky") : I18n.t("weather.conditions.clear_night", "Clear night");
                break;
            case 1:
                icon = isDaytime ? "sunny.svg" : "nightlight.svg";
                desc = isDaytime ? I18n.t("weather.conditions.mainly_clear_day", "Mostly clear") : I18n.t("weather.conditions.mainly_clear_night", "Clear night");
                break;
            case 2:
                icon = isDaytime ? "partly-cloudy-day.svg" : "partly-cloudy-night.svg";
                desc = I18n.t("weather.conditions.partly_cloudy", "Partly cloudy");
                break;
            case 3:
                icon = "cloud.svg";
                desc = I18n.t("weather.conditions.overcast", "Overcast / Cloudy");
                break;
            case 45:
            case 48:
                icon = "foggy.svg";
                desc = I18n.t("weather.conditions.fog", "Fog or mist");
                break;
            case 51:
            case 53:
            case 55:
                icon = "rainy-light.svg";
                desc = I18n.t("weather.conditions.drizzle", "Drizzle");
                break;
            case 56:
            case 57:
                icon = "rainy-snow.svg";
                desc = I18n.t("weather.conditions.freezing_drizzle", "Freezing drizzle");
                break;
            case 61:
                icon = "rainy-light.svg";
                desc = I18n.t("weather.conditions.rain_light", "Light rain");
                break;
            case 63:
            case 80:
                icon = "rainy.svg";
                desc = I18n.t("weather.conditions.rain_moderate", "Moderate rain");
                break;
            case 65:
            case 81:
            case 82:
                icon = "rainy-heavy.svg";
                desc = I18n.t("weather.conditions.rain_heavy", "Heavy rain");
                break;
            case 66:
            case 67:
                icon = "rainy-snow.svg";
                desc = I18n.t("weather.conditions.freezing_rain", "Freezing rain");
                break;
            case 71:
            case 73:
            case 77:
                icon = "snowing.svg";
                desc = I18n.t("weather.conditions.snow_light", "Light snow");
                break;
            case 75:
            case 85:
            case 86:
                icon = "cloudy-snowing.svg";
                desc = I18n.t("weather.conditions.snow_heavy", "Heavy snow");
                break;
            case 95:
                icon = "thunderstorm.svg";
                desc = I18n.t("weather.conditions.thunderstorm", "Thunderstorm");
                break;
            case 96:
            case 99:
                icon = "thunderstorm.svg";
                desc = I18n.t("weather.conditions.thunderstorm_hail", "Thunderstorm with hail");
                break;
            default:
                icon = isDaytime ? "sunny.svg" : "nightlight.svg";
                desc = I18n.t("weather.conditions.clear", "Clear");
                break;
        }

        return { icon: icon, desc: desc };
    }

    // Lectura y Escritura de Caché en Disco
    FileView {
        id: cacheReader
        path: root.cachePath
        watchChanges: false
        onLoaded: {
            try {
                var raw = cacheReader.text();
                if (raw && raw.trim() !== "") {
                    var cached = JSON.parse(raw);
                    root._applyParsedData(cached, true);
                }
            } catch(e) {
                console.warn("[WeatherService] Error reading weather cache:", e);
            }
        }
    }

    Process {
        id: cacheWriter
        property string payload: ""
        command: [
            "sh", "-c",
            "mkdir -p \"$(dirname \"$2\")\" && printf '%s' \"$1\" > \"$2.tmp\" && mv \"$2.tmp\" \"$2\"",
            "_",
            payload,
            root.cachePath
        ]
        running: false
        Component.onDestruction: running = false
        onExited: running = false
    }

    function _saveCache(data) {
        try {
            cacheWriter.payload = JSON.stringify(data);
            cacheWriter.running = true;
        } catch(e) {
            console.warn("[WeatherService] Error saving cache:", e);
        }
    }

    // Temporizador Periódico
    Timer {
        id: refreshTimer
        interval: Math.max(10, WeatherConfig.refreshInterval) * 60 * 1000
        repeat: true
        running: root.enabled
        onTriggered: root.refresh()
    }

    // Conexiones reactivas a WeatherConfig e I18n
    Connections {
        target: WeatherConfig
        function onAutoLocationChanged() {
            if (root._suppressConfigRefresh) return;
            if (WeatherConfig.autoLocation) root.detectLocation();
            else root.refresh();
        }
        function onLatitudeChanged() { if (!root._suppressConfigRefresh) root.refresh(); }
        function onLongitudeChanged() { if (!root._suppressConfigRefresh) root.refresh(); }
        function onTempUnitChanged() { root.refresh(); }
        function onWindUnitChanged() { root.refresh(); }
    }

    Connections {
        target: I18n
        function onStringsChanged() {
            root._retranslate();
        }
    }

    function _retranslate() {
        if (root._lastPayload) {
            root._applyParsedData(root._lastPayload, root._lastFromCache, true);
        } else {
            var mapped = root.mapWmo(root.weatherCode, root.isDay);
            root.conditionText = mapped.desc;
            if (!root.isLoading) {
                root.statusMsg = I18n.t("common.states.ready", "Ready");
            }
        }
    }

    // Consulta Pública Principal (refresh)
    function refresh() {
        if (!root.enabled) return;

        var hasCoords = (root.latitude !== undefined && root.latitude !== null && !isNaN(root.latitude))
                     && (root.longitude !== undefined && root.longitude !== null && !isNaN(root.longitude));
        if (WeatherConfig.autoLocation && !hasCoords) {
            root.detectLocation();
            return;
        }

        root._fetchWeather(WeatherConfig.latitude, WeatherConfig.longitude);
    }

    // Geolocalización Automática por IP
    function detectLocation(callback) {
        if (!root.enabled) {
            if (typeof callback === "function") callback(false, null);
            return;
        }
        root.isLoading = true;
        root.statusMsg = I18n.t("weather.status.detecting_ip", "Detecting location via IP...");

        var xhr = new XMLHttpRequest();
        root._trackXhr(xhr);
        xhr.open("GET", "https://ipwho.is/");
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            root._untrackXhr(xhr);
            if (root._destroyed) return;
            if (xhr.status === 200) {
                try {
                    var data = JSON.parse(xhr.responseText);
                    if (data && data.success === true && typeof data.latitude === "number" && typeof data.longitude === "number") {
                        root._suppressConfigRefresh = true;
                        try {
                            WeatherConfig.cityName = data.city || I18n.t("weather.status.current_location", "Current location");
                            WeatherConfig.countryCode = data.country_code || "";
                            WeatherConfig.latitude = data.latitude;
                            WeatherConfig.longitude = data.longitude;
                        } finally {
                            root._suppressConfigRefresh = false;
                        }
                        root.cityName = WeatherConfig.cityName;
                        root.countryCode = WeatherConfig.countryCode;
                        root.latitude = data.latitude;
                        root.longitude = data.longitude;
                        root._fetchWeather(data.latitude, data.longitude);
                        if (typeof callback === "function") callback(true, data);
                        return;
                    }
                } catch(e) {
                    console.warn("[WeatherService] Error parsing IP geolocation:", e);
                }
            }
            // Fallback si falla la geolocalización
            root._fetchWeather(WeatherConfig.latitude, WeatherConfig.longitude);
            if (typeof callback === "function") callback(false, null);
        };
        xhr.send();
    }

    // Búsqueda de Ciudades con Open-Meteo Geocoding
    function searchCity(query, callback) {
        if (!query || query.trim().length < 2) {
            if (typeof callback === "function") callback([]);
            return;
        }

        var url = "https://geocoding-api.open-meteo.com/v1/search?name=" +
                  encodeURIComponent(query.trim()) +
                  "&count=6&language=" + (I18n.currentLanguage ? I18n.currentLanguage.split('_')[0] : "en") + "&format=json";

        var xhr = new XMLHttpRequest();
        root._trackXhr(xhr);
        xhr.open("GET", url);
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            root._untrackXhr(xhr);
            if (root._destroyed) return;
            if (xhr.status === 200) {
                try {
                    var data = JSON.parse(xhr.responseText);
                    if (typeof callback === "function") callback(data.results || []);
                } catch(e) {
                    if (typeof callback === "function") callback([]);
                }
            } else {
                if (typeof callback === "function") callback([]);
            }
        };
        xhr.send();
    }

    // Establecer Ciudad Manualmente
    function setCity(name, country, lat, lon) {
        root._suppressConfigRefresh = true;
        try {
            WeatherConfig.autoLocation = false;
            WeatherConfig.cityName = name;
            WeatherConfig.countryCode = country;
            WeatherConfig.latitude = lat;
            WeatherConfig.longitude = lon;
        } finally {
            root._suppressConfigRefresh = false;
        }
        root.cityName = name;
        root.countryCode = country;
        root.latitude = lat;
        root.longitude = lon;
        root._fetchWeather(lat, lon);
    }

    // Consulta Privada a Open-Meteo
    function _fetchWeather(lat, lon) {
        if (root._destroyed) return;
        root.isLoading = true;
        root.statusMsg = I18n.t("weather.status.fetching", "Updating forecast...");

        var tempUnitParam = WeatherConfig.tempUnit === "fahrenheit" ? "&temperature_unit=fahrenheit" : "";
        var windUnitParam = "";
        if (WeatherConfig.windUnit === "ms") windUnitParam = "&wind_speed_unit=ms";
        else if (WeatherConfig.windUnit === "mph") windUnitParam = "&wind_speed_unit=mph";
        else if (WeatherConfig.windUnit === "knots") windUnitParam = "&wind_speed_unit=kn";

        var url = "https://api.open-meteo.com/v1/forecast?" +
                  "latitude=" + lat +
                  "&longitude=" + lon +
                  "&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,precipitation,weather_code,wind_speed_10m" +
                  "&hourly=temperature_2m,weather_code,precipitation_probability,is_day" +
                  "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,uv_index_max" +
                  "&timezone=auto&forecast_days=7" +
                  tempUnitParam + windUnitParam;

        var xhr = new XMLHttpRequest();
        root._trackXhr(xhr);
        xhr.open("GET", url);
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            root._untrackXhr(xhr);
            if (root._destroyed) return;
            root.isLoading = false;

            if (xhr.status === 200) {
                try {
                    var json = JSON.parse(xhr.responseText);
                    root._applyParsedData(json, false);
                    root._saveCache(json);
                } catch (e) {
                    root.statusMsg = I18n.t("weather.status.parse_error", "Error processing weather data");
                    console.error("[WeatherService] Parse error:", e);
                }
            } else {
                root.statusMsg = I18n.t("weather.status.network_error", "Weather service connection error");
            }
        };
        xhr.send();
    }

    // Aplicación de Datos Parseados
    function _applyParsedData(json, isFromCache, keepTimestamp) {
        if (!json || !json.current) return;

        root._lastPayload = json;
        root._lastFromCache = !!isFromCache;

        var cur = json.current;
        var daily = json.daily;
        var hourly = json.hourly;

        root.currentTemp = cur.temperature_2m;
        root.feelsLike = cur.apparent_temperature;
        root.humidity = cur.relative_humidity_2m;
        root.windSpeed = cur.wind_speed_10m;
        root.weatherCode = cur.weather_code;
        root.isDay = cur.is_day === 1;

        if (daily && Array.isArray(daily.temperature_2m_min) && daily.temperature_2m_min.length > 0) {
            root.tempMin = daily.temperature_2m_min[0];
            root.tempMax = (Array.isArray(daily.temperature_2m_max) && daily.temperature_2m_max.length > 0) ? daily.temperature_2m_max[0] : daily.temperature_2m_min[0];
            root.precipProb = (Array.isArray(daily.precipitation_probability_max) && daily.precipitation_probability_max.length > 0) ? (daily.precipitation_probability_max[0] || 0) : 0;
            root.uvIndex = (Array.isArray(daily.uv_index_max) && daily.uv_index_max.length > 0) ? (daily.uv_index_max[0] || 0) : 0;
        }

        var mapped = root.mapWmo(root.weatherCode, root.isDay);
        root.iconName = mapped.icon;
        root.conditionText = mapped.desc;

        if (!keepTimestamp || root.lastUpdated === "--:--") {
            root.lastUpdated = Qt.formatTime(new Date(), "HH:mm");
        }
        root.statusMsg = isFromCache
            ? I18n.t("weather.status.cached", "Cached data")
            : I18n.t("weather.status.updated_at", "Updated at %1").replace("%1", root.lastUpdated);

        // Parsear Horas (próximas 16 horas)
        var hList = [];
        var curIsoHour = cur.time ? cur.time.substring(0, 13) : "";
        var startIdx = 0;

        if (hourly && hourly.time) {
            for (var i = 0; i < hourly.time.length; i++) {
                if (hourly.time[i].indexOf(curIsoHour) === 0) {
                    startIdx = i;
                    break;
                }
            }
            for (var h = startIdx; h < Math.min(startIdx + 16, hourly.time.length); h++) {
                var tStr = (hourly.time[h] || "").substring(11, 16);
                var hCode = (Array.isArray(hourly.weather_code) && h < hourly.weather_code.length) ? hourly.weather_code[h] : 0;
                var hDay = (Array.isArray(hourly.is_day) && h < hourly.is_day.length) ? (hourly.is_day[h] === 1) : true;
                var hTemp = (Array.isArray(hourly.temperature_2m) && h < hourly.temperature_2m.length) ? hourly.temperature_2m[h] : 0;
                var hPop = (Array.isArray(hourly.precipitation_probability) && h < hourly.precipitation_probability.length) ? (hourly.precipitation_probability[h] || 0) : 0;
                var hMap = root.mapWmo(hCode, hDay);
                hList.push({
                    time: (h === startIdx) ? I18n.t("common.calendar.now", "Now") : tStr,
                    temp: Math.round(hTemp),
                    code: hCode,
                    isDay: hDay,
                    icon: hMap.icon,
                    pop: hPop
                });
            }
        }
        root.hourlyForecast = hList;

        // Parsear Días (7 días)
        var daysMed = I18n.tArr("common.calendar.days_medium");
        var dayNames = (daysMed && daysMed.length === 7) ? daysMed : ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
        var dList = [];
        if (daily && daily.time) {
            for (var j = 0; j < daily.time.length; j++) {
                var dateObj = new Date(daily.time[j] + "T12:00:00");
                var dayIdx = dateObj.getDay();
                var dayLabel = (j === 0) ? I18n.t("common.calendar.today", "Today") : (dayNames[dayIdx] || "");
                var dCode = (Array.isArray(daily.weather_code) && j < daily.weather_code.length) ? daily.weather_code[j] : 0;
                var dMin = (Array.isArray(daily.temperature_2m_min) && j < daily.temperature_2m_min.length) ? daily.temperature_2m_min[j] : 0;
                var dMax = (Array.isArray(daily.temperature_2m_max) && j < daily.temperature_2m_max.length) ? daily.temperature_2m_max[j] : 0;
                var dPop = (Array.isArray(daily.precipitation_probability_max) && j < daily.precipitation_probability_max.length) ? (daily.precipitation_probability_max[j] || 0) : 0;
                var dMap = root.mapWmo(dCode, true);
                dList.push({
                    day: dayLabel,
                    min: Math.round(dMin),
                    max: Math.round(dMax),
                    code: dCode,
                    icon: dMap.icon,
                    desc: dMap.desc,
                    pop: dPop
                });
            }
        }
        root.dailyForecast = dList;
    }

    Component.onCompleted: {
        if (WeatherConfig.autoLocation) {
            detectLocation();
        } else {
            refresh();
        }
    }

    Component.onDestruction: {
        root._destroyed = true;
        refreshTimer.stop();
        for (var i = 0; i < root._activeXhrs.length; i++) {
            try { root._activeXhrs[i].abort(); } catch (e) {}
        }
        root._activeXhrs = [];
    }
}
