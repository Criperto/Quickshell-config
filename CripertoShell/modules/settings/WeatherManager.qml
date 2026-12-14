// Vista de configuración del módulo Clima para ConfigApp.

import "."
import CripertoShell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

Item {
    id: root

    property bool _destroyed: false
    Component.onDestruction: _destroyed = true

    // Estado Local para Búsqueda
    property var searchResults: []
    property bool isSearching: false

    function doSearch(text) {
        if (!text || text.trim().length < 2) {
            root.searchResults = [];
            root.isSearching = false;
            return;
        }
        root.isSearching = true;
        WeatherService.searchCity(text, function(results) {
            if (root._destroyed) return;
            root.searchResults = results || [];
            root.isSearching = false;
        });
    }

    // Contenido Principal Scrollable
    Flickable {
        id: scroll
        anchors.fill: parent
        contentHeight: mainCol.implicitHeight + 24
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: CustomScrollBar { id: vbar }

        ColumnLayout {
            id: mainCol
            x: 10
            width: scroll.width - 20 - vbar.reservedSpace
            spacing: 14

            // TÍTULO Y SUBTÍTULO (Copiado exacto de SchemaForm / DateTimeManager)
            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: 2
                Layout.bottomMargin: 6
                spacing: 4

                Text {
                    text: I18n.t("config.weather.title", "Clima")
                    color: Theme.text
                    font {
                        pixelSize: Theme.fontSizeDisplay
                        bold: true
                        family: Theme.fontFamilyDisplay
                    }
                }

                Text {
                    text: I18n.t("config.weather.subtitle", "Ubicación, unidades meteorológicas y frecuencia de actualización")
                    color: Theme.muted
                    font {
                        pixelSize: Theme.fontSizeBodySecondary
                        family: Theme.fontFamily
                    }
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                }
            }

            // HERO CARD: Previsualización en Vivo del Clima
            Rectangle {
                Layout.fillWidth: true
                height: 110
                radius: 10
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.35)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 14
                    spacing: 14

                    // Información y Temperatura
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        RowLayout {
                            spacing: 6
                            Image {
                                width: 14; height: 14
                                source: Theme.iconsPath + "weather/thermostat.svg"
                                sourceSize: Qt.size(14, 14)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: Theme.accent
                                }
                            }
                            Text {
                                text: (WeatherService.cityName || WeatherConfig.cityName) + ((WeatherService.countryCode || WeatherConfig.countryCode) ? (", " + (WeatherService.countryCode || WeatherConfig.countryCode)) : "")
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBody; bold: true }
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            text: Math.round(WeatherService.currentTemp) + "°"
                            color: Theme.text
                            font {
                                family: Theme.fontFamilyDisplay
                                pixelSize: 36
                                weight: Font.Bold
                            }
                        }

                        Text {
                            text: I18n.t("config.weather.last_sync", "Última sincronización:") + " " + WeatherService.lastUpdated + "  ·  " + WeatherService.conditionText
                            color: Theme.muted
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeCaption }
                        }
                    }

                    // Icono Hero Grande y Botón Refrescar
                    RowLayout {
                        Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                        spacing: 12

                        Image {
                            width: 48; height: 48
                            source: WeatherService.iconPath
                            sourceSize: Qt.size(48, 48)
                            layer.enabled: !WeatherConfig.useColoredIcons
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: Theme.accent
                            }
                        }

                        SettingsActionButton {
                            implicitWidth: 32
                            implicitHeight: 32
                            iconSize: 16
                            iconSource: Theme.iconsPath + "refresh.svg"
                            iconSpin: WeatherService.isLoading
                            btnColor: Theme.accent
                            onClicked: WeatherService.refresh()
                        }
                    }
                }
            }

            // 1. sección: ubicación
            SettingsHeader { topSpacing: 10; bottomSpacing: 4; titlePixelSize: Theme.fontSizeBodySecondary; title: I18n.t("config.weather.header_location", "Ubicación") }

            // Fila: Ubicación Automática por IP
            SettingsRow {
                title: I18n.t("config.weather.auto_location", "Ubicación automática")
                comment: I18n.t("config.weather.auto_location_comment", "Detecta tu ciudad automáticamente usando geolocalización por IP")
                SettingsSwitch {
                    elastic: true
                    checked: WeatherConfig.autoLocation
                    onToggled: WeatherConfig.autoLocation = !WeatherConfig.autoLocation
                }
            }

            // Fila de Búsqueda Interactiva de Ciudad
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: searchCol.implicitHeight + 16
                radius: 8
                color: "transparent"
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                border.width: 1

                ColumnLayout {
                    id: searchCol
                    anchors.fill: parent
                    anchors.margins: 12
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: I18n.t("config.weather.city_search", "Buscar ciudad")
                            color: Theme.text
                            font { pixelSize: Theme.fontSizeSubheading; family: Theme.fontFamily }
                        }

                        Item { Layout.fillWidth: true }

                        // Botón Detectar Ahora
                        SettingsActionButton {
                            implicitHeight: 30
                            fontSize: Theme.fontSizeBodySecondary
                            iconSize: 14
                            iconSource: Theme.iconsPath + "search.svg"
                            text: I18n.t("config.weather.detect_now", "Detectar ahora")
                            btnColor: Theme.accent
                            onClicked: WeatherService.detectLocation()
                        }
                    }

                    // Input de Búsqueda (Conforme 100% a la Regla 9 de .instrucciones.md)
                    Rectangle {
                        id: inputWrapper
                        Layout.fillWidth: true
                        implicitHeight: 38
                        radius: 10
                        color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.04), 0.35)
                        border.color: citySearchInput.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        border.width: 1

                        Behavior on border.color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 150 }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            spacing: 8

                            Image {
                                width: 14; height: 14
                                source: Theme.iconsPath + "search.svg"
                                sourceSize: Qt.size(14, 14)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: Theme.muted
                                }
                            }

                            TextInput {
                                id: citySearchInput
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                verticalAlignment: TextInput.AlignVCenter
                                color: Theme.text
                                clip: true
                                selectByMouse: true
                                CustomTextCursor {}
                                onTextChanged: searchDebouncer.restart()
                                onAccepted: searchDebouncer.restart()

                                font {
                                    pixelSize: Theme.fontSizeBody
                                    family: Theme.fontFamily
                                }

                                // Menú contextual custom (Regla 9 .instrucciones.md)
                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.RightButton
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.RightButton) {
                                            sharedContextMenu.open(parent)
                                        }
                                    }
                                }

                                Text {
                                    anchors.fill: parent
                                    verticalAlignment: Text.AlignVCenter
                                    text: I18n.t("config.weather.city_search_placeholder", "Escribe una ciudad (ej. Buenos Aires, Madrid)...")
                                    color: Theme.muted
                                    visible: citySearchInput.text === "" && !citySearchInput.activeFocus
                                    font {
                                        pixelSize: Theme.fontSizeBody
                                        family: Theme.fontFamily
                                        italic: true
                                    }
                                }
                            }

                            Timer {
                                id: searchDebouncer
                                interval: 350
                                repeat: false
                                onTriggered: root.doSearch(citySearchInput.text)
                            }

                            // Botón borrar () idéntico a SchemaForm
                            Rectangle {
                                visible: citySearchInput.text !== ""
                                width: 18
                                height: 18
                                radius: 9
                                color: xHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15) : "transparent"

                                HoverHandler {
                                    id: xHov
                                }

                                Text {
                                    anchors.centerIn: parent
                                    text: "✕"
                                    color: Theme.muted
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        citySearchInput.text = "";
                                        root.searchResults = [];
                                    }
                                }

                                Behavior on color {
                                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                    ColorAnimation { duration: 100 }
                                }
                            }
                        }
                    }

                    // Lista Desplegable de Resultados
                    Rectangle {
                        Layout.fillWidth: true
                        visible: root.searchResults.length > 0
                        height: Math.min(130, resultsCol.implicitHeight + 8)
                        radius: 8
                        color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.05), 1)
                        border.width: 1
                        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4)

                        ScrollView {
                            anchors.fill: parent
                            anchors.margins: 4
                            clip: true
                            ScrollBar.vertical: CustomScrollBar { id: searchSb; thickness: 3 }

                            ColumnLayout {
                                id: resultsCol
                                width: parent.width - searchSb.reservedSpace
                                spacing: 2

                                Repeater {
                                    model: root.searchResults
                                    delegate: Rectangle {
                                        Layout.fillWidth: true
                                        height: 26
                                        radius: 6
                                        color: itemHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15) : "transparent"

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 8
                                            anchors.rightMargin: 8
                                            spacing: 6

                                            Text {
                                                text: (modelData.name || "") + (modelData.admin1 ? (", " + modelData.admin1) : "") + " (" + (modelData.country_code || "") + ")"
                                                color: itemHov.hovered ? Theme.accent : Theme.text
                                                font { family: Theme.fontFamily; pixelSize: Theme.fontSizeBodySecondary }
                                                Layout.fillWidth: true
                                                elide: Text.ElideRight
                                            }
                                        }

                                        HoverHandler { id: itemHov }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: {
                                                WeatherService.setCity(modelData.name, modelData.country_code || "", modelData.latitude, modelData.longitude);
                                                root.searchResults = [];
                                                citySearchInput.text = "";
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Badges con las coordenadas actuales
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            height: 22
                            radius: 6
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                            implicitWidth: cityBadgeText.implicitWidth + 12
                            Text {
                                id: cityBadgeText
                                anchors.centerIn: parent
                                text: I18n.t("config.weather.city_label", "Ciudad:") + " " + WeatherConfig.cityName + " (" + WeatherConfig.countryCode + ")"
                                color: Theme.muted
                                font { pixelSize: Theme.fontSizeSmall; family: Theme.fontFamily }
                            }
                        }

                        Rectangle {
                            height: 22
                            radius: 6
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                            implicitWidth: coordsBadgeText.implicitWidth + 12
                            Text {
                                id: coordsBadgeText
                                anchors.centerIn: parent
                                text: I18n.t("config.weather.coords_label", "Coordenadas:") + " " + WeatherConfig.latitude.toFixed(2) + ", " + WeatherConfig.longitude.toFixed(2)
                                color: Theme.muted
                                font { pixelSize: Theme.fontSizeSmall; family: Theme.fontFamilyMonospace }
                            }
                        }
                    }
                }
            }

            // 2. sección: unidades de medida
            SettingsHeader { topSpacing: 10; bottomSpacing: 4; titlePixelSize: Theme.fontSizeBodySecondary; title: I18n.t("config.weather.header_units", "Measurement Units") }

            // Unidad de Temperatura
            SettingsSegmentedPicker {
                title: I18n.t("config.weather.temp_unit", "Temperature unit")
                comment: I18n.t("config.weather.temp_unit_comment", "Temperature scale used in widgets")
                labelPixelSize: Theme.fontSizeBodySecondary
                currentValue: WeatherConfig.tempUnit
                values: ["celsius", "fahrenheit"]
                labels: [I18n.t("config.weather.unit_celsius", "Celsius (°C)"), I18n.t("config.weather.unit_fahrenheit", "Fahrenheit (°F)")]
                onSelected: val => WeatherConfig.tempUnit = val
            }

            // Unidad de Viento
            SettingsSegmentedPicker {
                title: I18n.t("config.weather.wind_unit", "Wind speed unit")
                comment: I18n.t("config.weather.wind_unit_comment", "Measurement unit for wind speed")
                labelPixelSize: Theme.fontSizeBodySecondary
                currentValue: WeatherConfig.windUnit
                values: ["kmh", "ms", "mph", "knots"]
                labels: ["km/h", "m/s", "mph", I18n.t("config.weather.wind_knots", "knots")]
                onSelected: val => WeatherConfig.windUnit = val
            }

            // 3. sección: frecuencia
            SettingsHeader { topSpacing: 10; bottomSpacing: 4; titlePixelSize: Theme.fontSizeBodySecondary; title: I18n.t("config.weather.header_behavior", "Frequency & Performance") }

            SettingsSegmentedPicker {
                title: I18n.t("config.weather.refresh_interval", "Update interval")
                comment: I18n.t("config.weather.refresh_interval_comment", "How often new weather data is fetched")
                labelPixelSize: Theme.fontSizeBodySecondary
                currentValue: String(WeatherConfig.refreshInterval)
                values: [15, 30, 60, 120]
                labels: ["15 min", "30 min", I18n.t("config.weather.interval_1h", "1 hour"), I18n.t("config.weather.interval_2h", "2 hours")]
                onSelected: val => WeatherConfig.refreshInterval = parseInt(val, 10)
            }

            // 4. sección: integración en el sistema
            SettingsHeader { topSpacing: 10; bottomSpacing: 4; titlePixelSize: Theme.fontSizeBodySecondary; title: I18n.t("config.weather.header_display", "System Integration") }

            SettingsRow {
                title: I18n.t("config.weather.use_colored_icons", "Colored weather icons")
                comment: I18n.t("config.weather.use_colored_icons_comment", "Display full-color illustrated weather icons instead of monochrome theme accent")
                SettingsSwitch {
                    elastic: true
                    checked: WeatherConfig.useColoredIcons
                    onToggled: WeatherConfig.useColoredIcons = !WeatherConfig.useColoredIcons
                }
            }

            SettingsRow {
                title: I18n.t("config.weather.weather_alerts", "Severe weather alerts")
                comment: I18n.t("config.weather.weather_alerts_comment", "Show desktop notifications for storms or extreme cold")
                SettingsSwitch {
                    elastic: true
                    checked: WeatherConfig.weatherAlerts
                    onToggled: WeatherConfig.weatherAlerts = !WeatherConfig.weatherAlerts
                }
            }

            Item { Layout.fillWidth: true; height: 16 }
        }
    }

    // Menú contextual compartido para campos de texto (Regla 9 .instrucciones.md)
    ContextMenu {
        id: sharedContextMenu
    }
}
