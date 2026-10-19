// WeatherManager.qml — Vista de configuración del módulo "Clima" para ConfigApp.
//
// Diseño 100% consistente con SchemaForm y los módulos oficiales de ConfigApp:
//   • Título y subtítulo con dimensiones y tipografías idénticas a SchemaForm/DateTimeManager.
//   • Separadores de sección (FormHeader) idénticos a SchemaForm.
//   • Switches líquidos y elásticos sin texto interior (FormBoolRow).
//   • Selectores de opciones segmentados a ancho completo con SpringAnimation (FormEnumField).
//   • Campo de texto de búsqueda según la Regla 9 de .instrucciones.md (cursor acentuado, selección con acento, menú contextual ContextMenu, botón limpiar ✕ y placeholder).
//   • Tarjeta Hero de previsualización en vivo.

import "."
import quickshell 1.0
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

Item {
    id: root

    // ── Componentes de UI Extraídos Directamente de SchemaForm ────────────────

    // 1. Separador de Sección (idéntico a headerField en SchemaForm)
    component FormHeader: ColumnLayout {
        id: hf
        property string title: ""
        Layout.fillWidth: true
        spacing: 0

        Item { Layout.fillWidth: true; height: 10 }

        Text {
            text: hf.title
            color: Theme.accent
            font {
                pixelSize: Theme.fontSizeBodySecondary
                bold: true
                family: Theme.fontFamily
                capitalization: Font.AllUppercase
                letterSpacing: 1.2
            }
        }

        Rectangle {
            Layout.fillWidth: true; height: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        }

        Item { Layout.fillWidth: true; height: 4 }
    }

    // 2. Fila Booleana con Switch Líquido a la Derecha (idéntico a boolField en SchemaForm)
    component FormBoolRow: Rectangle {
        id: bf
        property string title: ""
        property string comment: ""
        property bool checked: false
        signal toggled()

        Layout.fillWidth: true
        implicitHeight: bf.comment !== "" ? 52 : 44
        radius: 8
        color: "transparent"
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
        border.width: 1

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 10

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    text: bf.title
                    color: Theme.text
                    font {
                        pixelSize: Theme.fontSizeSubheading
                        family: Theme.fontFamily
                    }
                }

                Text {
                    visible: bf.comment !== ""
                    text: bf.comment
                    color: Theme.muted
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    font {
                        pixelSize: Theme.fontSizeBodySecondary
                        family: Theme.fontFamily
                    }
                }
            }

            // Switch líquido elástico de SchemaForm (sin texto adentro)
            Rectangle {
                id: swRect
                width: 40
                height: 22
                radius: 11
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                color: bf.checked
                    ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.7)
                    : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.35)

                Behavior on color {
                    ColorAnimation { duration: 220 }
                }

                Rectangle {
                    id: swThumb
                    width: swMouse.pressed ? 19 : 14
                    height: 14
                    radius: 7
                    color: Theme.text
                    anchors.verticalCenter: parent.verticalCenter
                    x: bf.checked ? parent.width - width - 4 : 4

                    Behavior on x {
                        NumberAnimation {
                            duration: 250
                            easing.type: Easing.OutBack
                        }
                    }

                    Behavior on width {
                        NumberAnimation {
                            duration: 150
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                MouseArea {
                    id: swMouse
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: bf.toggled()
                }
            }
        }
    }

    // 3. Campo Enum Segmentado con Cápsula Activa Spring (idéntico a enumField en SchemaForm)
    component FormEnumField: ColumnLayout {
        id: ef
        property string title: ""
        property string comment: ""
        property var values: []
        property var labels: []
        property var currentValue
        signal selected(var val)

        Layout.fillWidth: true
        spacing: 6

        Text {
            text: ef.title
            color: Theme.text
            font {
                pixelSize: Theme.fontSizeSubheading
                family: Theme.fontFamily
            }
        }

        Rectangle {
            id: enumContainer
            property var segmentRefs: []
            readonly property int activeIndex: ef.values.indexOf(ef.currentValue)
            property bool isLoaded: false

            Layout.fillWidth: true
            implicitHeight: 32
            radius: 10
            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.04, 0.35)
            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            border.width: 1
            clip: true

            Component.onCompleted: {
                Qt.callLater(function() {
                    enumContainer.isLoaded = true;
                });
            }

            // Cápsula activa flotante con SpringAnimation elástica
            Rectangle {
                id: activeIndicator
                readonly property var activeRef: enumContainer.segmentRefs[enumContainer.activeIndex] ?? null
                property real idealX: activeRef ? activeRef.x + enumRow.x : 2
                property real idealWidth: activeRef ? activeRef.width : 0
                readonly property real leftBound: 2
                readonly property real rightBound: Math.max(leftBound, parent ? parent.width - 2 : 2)
                readonly property real visualLeft: Math.max(leftBound, idealX)
                readonly property real visualRight: Math.min(rightBound, idealX + idealWidth)

                z: 1
                height: parent.height - 4
                radius: 8
                anchors.verticalCenter: parent.verticalCenter
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                border.width: 1
                x: visualLeft
                width: Math.max(0, visualRight - visualLeft)

                Behavior on idealX {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && enumContainer.isLoaded
                    SpringAnimation {
                        spring: 4.5
                        damping: 0.35
                        mass: 0.65
                        epsilon: 0.25
                    }
                }

                Behavior on idealWidth {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive && enumContainer.isLoaded
                    SpringAnimation {
                        spring: 4.5
                        damping: 0.35
                        mass: 0.65
                        epsilon: 0.25
                    }
                }
            }

            RowLayout {
                id: enumRow
                anchors.fill: parent
                anchors.margins: 2
                spacing: 4

                Repeater {
                    model: ef.values
                    delegate: Rectangle {
                        id: segmentBtn
                        required property var modelData
                        required property int index
                        readonly property bool isSelected: modelData === ef.currentValue

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        color: "transparent"

                        Component.onCompleted: {
                            var refs = enumContainer.segmentRefs.slice();
                            refs[index] = segmentBtn;
                            enumContainer.segmentRefs = refs;
                        }

                        Text {
                            anchors.centerIn: parent
                            text: (index < ef.labels.length) ? ef.labels[index] : modelData
                            color: segmentBtn.isSelected ? Theme.accent : Theme.muted
                            font {
                                pixelSize: Theme.fontSizeBodySecondary
                                bold: segmentBtn.isSelected
                                family: Theme.fontFamily
                            }
                            Behavior on color {
                                ColorAnimation { duration: 120 }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ef.selected(modelData)
                        }
                    }
                }
            }
        }

        Text {
            visible: ef.comment !== ""
            text: ef.comment
            color: Theme.muted
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            font {
                pixelSize: Theme.fontSizeBodySecondary
                family: Theme.fontFamily
            }
        }
    }

    // ── Estado Local para Búsqueda ───────────────────────────────────────────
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
            root.searchResults = results || [];
            root.isSearching = false;
        });
    }

    // ── Contenido Principal Scrollable ───────────────────────────────────────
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

            // ── TÍTULO Y SUBTÍTULO (Copiado exacto de SchemaForm / DateTimeManager) ──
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

            // ── HERO CARD: Previsualización en Vivo del Clima ────────────────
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

                        Rectangle {
                            width: 32; height: 32
                            radius: 8
                            color: refHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.15) : Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Theme.surface.hsvValue + 0.06, 1)
                            border.color: refHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                            border.width: 1

                            HoverHandler { id: refHov }

                            Image {
                                anchors.centerIn: parent
                                width: 16; height: 16
                                source: Theme.iconsPath + "refresh.svg"
                                sourceSize: Qt.size(16, 16)
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: refHov.hovered ? Theme.accent : Theme.text
                                }

                                // REGLA: NumberAnimation estándar en rotación (NO RotationAnimator)
                                NumberAnimation on rotation {
                                    running: WeatherService.isLoading
                                    from: 0; to: 360
                                    duration: 800
                                    loops: Animation.Infinite
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: WeatherService.refresh()
                            }
                        }
                    }
                }
            }

            // ── 1. SECCIÓN: UBICACIÓN ────────────────────────────────────────
            FormHeader { title: I18n.t("config.weather.header_location", "Ubicación") }

            // Fila: Ubicación Automática por IP
            FormBoolRow {
                title: I18n.t("config.weather.auto_location", "Ubicación automática")
                comment: I18n.t("config.weather.auto_location_comment", "Detecta tu ciudad automáticamente usando geolocalización por IP")
                checked: WeatherConfig.autoLocation
                onToggled: WeatherConfig.autoLocation = !WeatherConfig.autoLocation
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
                        Rectangle {
                            height: 28
                            implicitWidth: detectRow.implicitWidth + 16
                            radius: 8
                            color: detHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12)
                            border.width: 1
                            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)

                            HoverHandler { id: detHov }

                            RowLayout {
                                id: detectRow
                                anchors.centerIn: parent
                                spacing: 6

                                Image {
                                    width: 14; height: 14
                                    source: Theme.iconsPath + "search.svg"
                                    sourceSize: Qt.size(14, 14)
                                    layer.enabled: true
                                    layer.effect: MultiEffect {
                                        colorization: 1.0
                                        colorizationColor: Theme.accent
                                    }
                                }

                                Text {
                                    text: I18n.t("config.weather.detect_now", "Detectar ahora")
                                    color: Theme.accent
                                    font { pixelSize: Theme.fontSizeBodySecondary; bold: true; family: Theme.fontFamily }
                                }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: WeatherService.detectLocation()
                            }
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
                                selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                selectedTextColor: Theme.text
                                onTextChanged: searchDebouncer.restart()
                                onAccepted: searchDebouncer.restart()

                                font {
                                    pixelSize: Theme.fontSizeBody
                                    family: Theme.fontFamily
                                }

                                cursorDelegate: Component {
                                    Rectangle {
                                        width: 2.5
                                        radius: 1.25
                                        color: Theme.accent
                                    }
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

                            // Botón borrar (✕) idéntico a SchemaForm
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

            // ── 2. SECCIÓN: UNIDADES DE MEDIDA ───────────────────────────────
            FormHeader { title: I18n.t("config.weather.header_units", "Unidades de Medida") }

            // Unidad de Temperatura
            FormEnumField {
                title: I18n.t("config.weather.temp_unit", "Unidad de temperatura")
                comment: I18n.t("config.weather.temp_unit_comment", "Escala de temperatura empleada en los widgets")
                currentValue: WeatherConfig.tempUnit
                values: ["celsius", "fahrenheit"]
                labels: [I18n.t("config.weather.unit_celsius", "Celsius (°C)"), I18n.t("config.weather.unit_fahrenheit", "Fahrenheit (°F)")]
                onSelected: val => WeatherConfig.tempUnit = val
            }

            // Unidad de Viento
            FormEnumField {
                title: I18n.t("config.weather.wind_unit", "Unidad de viento")
                comment: I18n.t("config.weather.wind_unit_comment", "Unidad de medida para la velocidad del viento")
                currentValue: WeatherConfig.windUnit
                values: ["kmh", "ms", "mph", "knots"]
                labels: ["km/h", "m/s", "mph", "nudos"]
                onSelected: val => WeatherConfig.windUnit = val
            }

            // ── 3. SECCIÓN: FRECUENCIA ───────────────────────────────────────
            FormHeader { title: I18n.t("config.weather.header_behavior", "Frecuencia") }

            FormEnumField {
                title: I18n.t("config.weather.refresh_interval", "Intervalo de actualización")
                comment: I18n.t("config.weather.refresh_interval_comment", "Frecuencia con la que se consultan nuevos datos meteorológicos")
                currentValue: WeatherConfig.refreshInterval
                values: [15, 30, 60, 120]
                labels: ["15 min", "30 min", "1 hora", "2 horas"]
                onSelected: val => WeatherConfig.refreshInterval = val
            }

            // ── 4. SECCIÓN: INTEGRACIÓN EN EL SISTEMA ────────────────────────
            FormHeader { title: I18n.t("config.weather.header_display", "Integración en el Sistema") }

            FormBoolRow {
                title: I18n.t("config.weather.use_colored_icons", "Iconos meteorológicos en color")
                comment: I18n.t("config.weather.use_colored_icons_comment", "Muestra iconos ilustrados a todo color en lugar del estilo monocromático")
                checked: WeatherConfig.useColoredIcons
                onToggled: WeatherConfig.useColoredIcons = !WeatherConfig.useColoredIcons
            }

            FormBoolRow {
                title: I18n.t("config.weather.weather_alerts", "Alertas de clima severo")
                comment: I18n.t("config.weather.weather_alerts_comment", "Muestra notificaciones de escritorio ante tormentas o frío extremo")
                checked: WeatherConfig.weatherAlerts
                onToggled: WeatherConfig.weatherAlerts = !WeatherConfig.weatherAlerts
            }

            Item { Layout.fillWidth: true; height: 16 }
        }
    }

    // Menú contextual compartido para campos de texto (Regla 9 .instrucciones.md)
    ContextMenu {
        id: sharedContextMenu
    }
}
