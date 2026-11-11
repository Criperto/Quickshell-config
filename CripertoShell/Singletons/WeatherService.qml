// WeatherService.qml — Singleton de backend meteorológico para Quickshell.
//
// CARACTERÍSTICAS:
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

    // ── Control de servicio y dependencias ───────────────────────────────────
    readonly property bool enabled: WeatherConfig.enabled && !GamemodeService.gamemodeActive
    readonly property string cachePath: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/quickshell/weather.json"

    // ── Estado público reactivo ──────────────────────────────────────────────
    property bool   isLoading: false
    property string statusMsg: "Listo"
    property string lastUpdated: "--:--"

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
    property string conditionText: "Despejado"
    property string iconName: "sunny.svg"
    readonly property string iconPath: Theme.iconsPath + "weather/" + (WeatherConfig.useColoredIcons ? "colored/" : "") + iconName
    readonly property string iconMonochromePath: Theme.iconsPath + "weather/" + iconName
    property int    humidity: 50
    property real   windSpeed: 10.0
    property int    precipProb: 0
    property real   uvIndex: 5.0

    // Pronósticos
    property var    hourlyForecast: [] // [{ time: "15:00", temp: 22, code: 0, isDay: true, icon: "sunny.svg", pop: 0 }, ...]
    property var    dailyForecast: []  // [{ day: "Hoy", min: 15, max: 25, code: 0, icon: "sunny.svg", desc: "Despejado", pop: 0 }, ...]

    // ── Mapeo WMO -> Icono SVG y Descripción Localizada ──────────────────────
    function mapWmo(code, isDaytime) {
        var icon = isDaytime ? "sunny.svg" : "nightlight.svg";
        var desc = isDaytime ? I18n.t("weather.conditions.clear_day", "Cielo despejado") : I18n.t("weather.conditions.clear_night", "Noche despejada");

        switch (code) {
            case 0:
                icon = isDaytime ? "sunny.svg" : "nightlight.svg";
                desc = isDaytime ? I18n.t("weather.conditions.clear_day", "Cielo despejado") : I18n.t("weather.conditions.clear_night", "Noche despejada");
                break;
            case 1:
                icon = isDaytime ? "sunny.svg" : "nightlight.svg";
                desc = isDaytime ? I18n.t("weather.conditions.mainly_clear_day", "Mayormente despejado") : I18n.t("weather.conditions.mainly_clear_night", "Noche clara");
                break;
            case 2:
                icon = isDaytime ? "partly-cloudy-day.svg" : "partly-cloudy-night.svg";
                desc = I18n.t("weather.conditions.partly_cloudy", "Parcialmente nublado");
                break;
            case 3:
                icon = "cloud.svg";
                desc = I18n.t("weather.conditions.overcast", "Cubierto / Nublado");
                break;
            case 45:
            case 48:
                icon = "foggy.svg";
                desc = I18n.t("weather.conditions.fog", "Niebla o neblina");
                break;
            case 51:
            case 53:
            case 55:
                icon = "rainy-light.svg";
                desc = I18n.t("weather.conditions.drizzle", "Llovizna / Garúa");
                break;
            case 56:
            case 57:
                icon = "rainy-snow.svg";
                desc = I18n.t("weather.conditions.freezing_drizzle", "Llovizna helada");
                break;
            case 61:
                icon = "rainy-light.svg";
                desc = I18n.t("weather.conditions.rain_light", "Lluvia ligera");
                break;
            case 63:
            case 80:
                icon = "rainy.svg";
                desc = I18n.t("weather.conditions.rain_moderate", "Lluvia moderada");
                break;
            case 65:
            case 81:
            case 82:
                icon = "rainy-heavy.svg";
                desc = I18n.t("weather.conditions.rain_heavy", "Lluvia intensa");
                break;
            case 66:
            case 67:
                icon = "rainy-snow.svg";
                desc = I18n.t("weather.conditions.freezing_rain", "Lluvia helada");
                break;
            case 71:
            case 73:
            case 77:
                icon = "snowing.svg";
                desc = I18n.t("weather.conditions.snow_light", "Nevada ligera");
                break;
            case 75:
            case 85:
            case 86:
                icon = "cloudy-snowing.svg";
                desc = I18n.t("weather.conditions.snow_heavy", "Nevada intensa");
                break;
            case 95:
                icon = "thunderstorm.svg";
                desc = I18n.t("weather.conditions.thunderstorm", "Tormenta eléctrica");
                break;
            case 96:
            case 99:
                icon = "thunderstorm.svg";
                desc = I18n.t("weather.conditions.thunderstorm_hail", "Tormenta con granizo");
                break;
            default:
                icon = isDaytime ? "sunny.svg" : "nightlight.svg";
                desc = I18n.t("weather.conditions.clear", "Despejado");
                break;
        }

        return { icon: icon, desc: desc };
    }

    // ── Lectura y Escritura de Caché en Disco ────────────────────────────────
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

    // ── Temporizador Periódico ───────────────────────────────────────────────
    Timer {
        id: refreshTimer
        interval: Math.max(10, WeatherConfig.refreshInterval) * 60 * 1000
        repeat: true
        running: root.enabled
        onTriggered: root.refresh()
    }

    // ── Conexiones reactivas a WeatherConfig ──────────────────────────────────
    Connections {
        target: WeatherConfig
        function onAutoLocationChanged() {
            if (WeatherConfig.autoLocation) root.detectLocation();
            else root.refresh();
        }
        function onLatitudeChanged() { root.refresh(); }
        function onLongitudeChanged() { root.refresh(); }
        function onTempUnitChanged() { root.refresh(); }
        function onWindUnitChanged() { root.refresh(); }
    }

    // ── Consulta Pública Principal (refresh) ──────────────────────────────────
    function refresh() {
        if (!root.enabled) return;

        if (WeatherConfig.autoLocation && (!root.latitude || !root.longitude)) {
            root.detectLocation();
            return;
        }

        root._fetchWeather(WeatherConfig.latitude, WeatherConfig.longitude);
    }

    // ── Geolocalización Automática por IP ────────────────────────────────────
    function detectLocation(callback) {
        root.isLoading = true;
        root.statusMsg = I18n.t("weather.status.detecting_ip", "Detectando ubicación por IP...");

        var xhr = new XMLHttpRequest();
        xhr.open("GET", "http://ip-api.com/json/?fields=status,country,countryCode,city,lat,lon,timezone");
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            if (xhr.status === 200) {
                try {
                    var data = JSON.parse(xhr.responseText);
                    if (data.status === "success") {
                        WeatherConfig.cityName = data.city || "Ubicación actual";
                        WeatherConfig.countryCode = data.countryCode || "";
                        WeatherConfig.latitude = data.lat;
                        WeatherConfig.longitude = data.lon;
                        root.cityName = WeatherConfig.cityName;
                        root.countryCode = WeatherConfig.countryCode;
                        root.latitude = data.lat;
                        root.longitude = data.lon;
                        root._fetchWeather(data.lat, data.lon);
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

    // ── Búsqueda de Ciudades con Open-Meteo Geocoding ─────────────────────────
    function searchCity(query, callback) {
        if (!query || query.trim().length < 2) {
            if (typeof callback === "function") callback([]);
            return;
        }

        var url = "https://geocoding-api.open-meteo.com/v1/search?name=" +
                  encodeURIComponent(query.trim()) +
                  "&count=6&language=" + (I18n.currentLanguage ? I18n.currentLanguage.split('_')[0] : "es") + "&format=json";

        var xhr = new XMLHttpRequest();
        xhr.open("GET", url);
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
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

    // ── Establecer Ciudad Manualmente ────────────────────────────────────────
    function setCity(name, country, lat, lon) {
        WeatherConfig.autoLocation = false;
        WeatherConfig.cityName = name;
        WeatherConfig.countryCode = country;
        WeatherConfig.latitude = lat;
        WeatherConfig.longitude = lon;
        root.cityName = name;
        root.countryCode = country;
        root.latitude = lat;
        root.longitude = lon;
        root._fetchWeather(lat, lon);
    }

    // ── Consulta Privada a Open-Meteo ────────────────────────────────────────
    function _fetchWeather(lat, lon) {
        root.isLoading = true;
        root.statusMsg = I18n.t("weather.status.fetching", "Actualizando pronóstico...");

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
        xhr.open("GET", url);
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE) return;
            root.isLoading = false;

            if (xhr.status === 200) {
                try {
                    var json = JSON.parse(xhr.responseText);
                    root._applyParsedData(json, false);
                    root._saveCache(json);
                } catch (e) {
                    root.statusMsg = I18n.t("weather.status.parse_error", "Error al procesar datos del clima");
                    console.error("[WeatherService] Parse error:", e);
                }
            } else {
                root.statusMsg = I18n.t("weather.status.network_error", "Error de conexión con el servicio de clima");
            }
        };
        xhr.send();
    }

    // ── Aplicación de Datos Parseados ────────────────────────────────────────
    function _applyParsedData(json, isFromCache) {
        if (!json || !json.current) return;

        var cur = json.current;
        var daily = json.daily;
        var hourly = json.hourly;

        root.currentTemp = cur.temperature_2m;
        root.feelsLike = cur.apparent_temperature;
        root.humidity = cur.relative_humidity_2m;
        root.windSpeed = cur.wind_speed_10m;
        root.weatherCode = cur.weather_code;
        root.isDay = cur.is_day === 1;

        if (daily && daily.temperature_2m_min && daily.temperature_2m_min.length > 0) {
            root.tempMin = daily.temperature_2m_min[0];
            root.tempMax = daily.temperature_2m_max[0];
            root.precipProb = daily.precipitation_probability_max[0] || 0;
            root.uvIndex = daily.uv_index_max[0] || 0;
        }

        var mapped = root.mapWmo(root.weatherCode, root.isDay);
        root.iconName = mapped.icon;
        root.conditionText = mapped.desc;

        var d = new Date();
        root.lastUpdated = Qt.formatTime(d, "HH:mm");
        root.statusMsg = isFromCache ? I18n.t("weather.status.cached", "Datos en caché") : I18n.t("weather.status.updated_at", "Actualizado a las %1").replace("%1", root.lastUpdated);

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
                var tStr = hourly.time[h].substring(11, 16);
                var hCode = hourly.weather_code[h];
                var hDay = hourly.is_day ? (hourly.is_day[h] === 1) : true;
                var hMap = root.mapWmo(hCode, hDay);
                hList.push({
                    time: (h === startIdx) ? I18n.t("common.calendar.now", "Ahora") : tStr,
                    temp: Math.round(hourly.temperature_2m[h]),
                    code: hCode,
                    isDay: hDay,
                    icon: hMap.icon,
                    pop: hourly.precipitation_probability ? hourly.precipitation_probability[h] : 0
                });
            }
        }
        root.hourlyForecast = hList;

        // Parsear Días (7 días)
        var daysMed = I18n.tArr("common.calendar.days_medium");
        var dayNames = (daysMed && daysMed.length === 7) ? daysMed : ["Dom", "Lun", "Mar", "Mié", "Jue", "Vie", "Sáb"];
        var dList = [];
        if (daily && daily.time) {
            for (var j = 0; j < daily.time.length; j++) {
                var dateObj = new Date(daily.time[j] + "T12:00:00");
                var dayLabel = (j === 0) ? I18n.t("common.calendar.today", "Hoy") : dayNames[dateObj.getDay()];
                var dCode = daily.weather_code[j];
                var dMap = root.mapWmo(dCode, true);
                dList.push({
                    day: dayLabel,
                    min: Math.round(daily.temperature_2m_min[j]),
                    max: Math.round(daily.temperature_2m_max[j]),
                    code: dCode,
                    icon: dMap.icon,
                    desc: dMap.desc,
                    pop: daily.precipitation_probability_max[j] || 0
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
}
