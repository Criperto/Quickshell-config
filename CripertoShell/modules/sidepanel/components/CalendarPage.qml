// ─────────────────────────────────────────────────────────────────────────────
// CalendarPage.qml — Página de Reloj y Calendario para el SidePanel
// ─────────────────────────────────────────────────────────────────────────────

import "."
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Item {
    id: root

    readonly property color accentTextColor: Theme.readableOn(Theme.accent, Theme.surface, 4.5)
    property var today: new Date()
    property int displayYear: today.getFullYear()
    property int displayMonth: today.getMonth()
    property int pendingMonth: 0
    property int pendingYear: 0
    property int slideDir: 1
    property string clockHHMM: Qt.formatTime(today, "HH:mm")
    property string clockSS: Qt.formatTime(today, "ss")
    property string todayFullLabel: {
        var days = I18n.tArr("common.calendar.days_long");
        var months = I18n.tArr("common.calendar.months_long");
        var of = I18n.t("common.calendar.of", "de");
        var dayIdx = today.getDay();
        var monthIdx = today.getMonth();
        var dayStr = (days && days.length > dayIdx) ? days[dayIdx] : today.toLocaleDateString(Qt.locale(), "dddd");
        var monthStr = (months && months.length > monthIdx) ? months[monthIdx] : today.toLocaleDateString(Qt.locale(), "MMMM");
        if (dayStr && dayStr.length > 0)
            dayStr = dayStr.charAt(0).toUpperCase() + dayStr.slice(1);

        return dayStr + " " + today.getDate() + " " + of + " " + monthStr;
    }
    property var monthNames: {
        var arr = I18n.tArr("common.calendar.months_title");
        return arr.length > 0 ? arr : ["Enero", "Febrero", "Marzo", "Abril", "Mayo", "Junio", "Julio", "Agosto", "Septiembre", "Octubre", "Noviembre", "Diciembre"];
    }
    readonly property bool isSundayFirst: SidePanelConfig.firstDayOfWeek === "sunday"
    property var dayNames: {
        if (root.isSundayFirst) {
            var arrSun = I18n.tArr("common.calendar.days_short");
            return arrSun.length > 0 ? arrSun : ["DO", "LU", "MA", "MI", "JU", "VI", "SA"];
        }
        var arr = I18n.tArr("common.calendar.days_short_mon_first");
        return arr.length > 0 ? arr : ["LU", "MA", "MI", "JU", "VI", "SA", "DO"];
    }

    function firstWeekday(year, month) {
        var d = new Date(year, month, 1).getDay();
        return root.isSundayFirst ? d : ((d + 6) % 7);
    }

    function daysInMonth(year, month) {
        return new Date(year, month + 1, 0).getDate();
    }

    function daysInPrevMonth(year, month) {
        return new Date(year, month, 0).getDate();
    }

    function goNext() {
        if (slideOutAnim.running)
            return ;

        slideDir = 1;
        pendingYear = (displayMonth === 11) ? displayYear + 1 : displayYear;
        pendingMonth = (displayMonth === 11) ? 0 : displayMonth + 1;
        slideOutAnim.start();
    }

    function goPrev() {
        if (slideOutAnim.running)
            return ;

        slideDir = -1;
        pendingYear = (displayMonth === 0) ? displayYear - 1 : displayYear;
        pendingMonth = (displayMonth === 0) ? 11 : displayMonth - 1;
        slideOutAnim.start();
    }

    function goToday() {
        if (slideOutAnim.running)
            return ;

        var t = new Date();
        var nm = t.getMonth(), ny = t.getFullYear();
        if (nm === displayMonth && ny === displayYear)
            return ;

        today = t;
        slideDir = (ny > displayYear || (ny === displayYear && nm > displayMonth)) ? 1 : -1;
        pendingMonth = nm;
        pendingYear = ny;
        slideOutAnim.start();
    }

    function copyText(t, summary) {
        var startCopy = function startCopy() {
            wlCopyProc.command = ["wl-copy", "--", t];
            wlCopyProc.running = true;
        };
        if (wlCopyProc.running) {
            wlCopyProc.running = false;
            Qt.callLater(startCopy);
        } else {
            startCopy();
        }
        var startNotify = function startNotify() {
            notifyProc.command = ["notify-send", "-u", "low", "-a", I18n.t("common.system", "Sistema"), summary || I18n.t("common.actions.copied", "Copiado"), t];
            notifyProc.running = true;
        };
        if (notifyProc.running) {
            notifyProc.running = false;
            Qt.callLater(startNotify);
        } else {
            startNotify();
        }
    }

    Timer {
        interval: 1000
        running: root.visible && (root.Window.window ? root.Window.window.visible : false)
        repeat: true
        onTriggered: root.today = new Date()
    }

    SequentialAnimation {
        id: slideOutAnim

        NumberAnimation {
            target: slideContent
            property: "x"
            to: -root.slideDir * calendarCard.width
            duration: 120
            easing.type: Easing.InCubic
        }

        ScriptAction {
            script: {
                root.displayMonth = root.pendingMonth;
                root.displayYear = root.pendingYear;
                slideContent.x = root.slideDir * calendarCard.width;
            }
        }

        NumberAnimation {
            target: slideContent
            property: "x"
            to: 0
            duration: 120
            easing.type: Easing.OutCubic
        }

    }

    // ── Clipboard + Notify (Copiado al portapapeles) ──────────────────────
    Process {
        id: wlCopyProc

        running: false
        Component.onDestruction: running = false
        onExited: running = false
    }

    Process {
        id: notifyProc

        running: false
        Component.onDestruction: running = false
        onExited: running = false
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 20

        // ── FILA SUPERIOR: RELOJ + CLIMA ACTUAL (ELEMENTOS SUELTOS) ────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            // Reloj Gigante y Fecha
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                RowLayout {
                    spacing: 0

                    Text {
                        text: root.clockHHMM
                        color: Theme.text

                        font {
                            family: Theme.fontFamilyDisplay
                            pixelSize: Math.round(56 * Theme.fontSizeScale)
                            weight: Font.Bold
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.copyText(root.clockHHMM, I18n.t("common.calendar.time_copied", "Hora copiada"))
                        }
                    }

                    Text {
                        text: ":" + root.clockSS
                        color: Theme.muted
                        Layout.alignment: Qt.AlignTop
                        topPadding: 10

                        font {
                            family: Theme.fontFamily
                            pixelSize: Math.round(24 * Theme.fontSizeScale)
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.copyText(root.clockHHMM + ":" + root.clockSS, I18n.t("common.calendar.time_copied", "Hora copiada"))
                        }
                    }
                }

                Item {
                    id: dateTextClip
                    Layout.fillWidth: true
                    Layout.minimumWidth: 0
                    Layout.preferredHeight: dateTextA.implicitHeight
                    implicitHeight: dateTextA.implicitHeight
                    clip: true

                    readonly property bool overflows: width > 0 && dateTextA.implicitWidth > width
                    readonly property real gap: 32
                    readonly property real stride: dateTextA.implicitWidth + gap
                    property real offset: 0

                    onWidthChanged: if (!overflows) offset = 0

                    SequentialAnimation on offset {
                        running: dateTextClip.overflows && Theme.animationsEnabled && !GamemodeService.gamemodeActive && root.visible && (root.Window.window ? root.Window.window.visible : false)
                        loops: GamemodeService.gamemodeActive ? 0 : Animation.Infinite
                        PauseAnimation { duration: 2500 }
                        NumberAnimation {
                            from: 0; to: -dateTextClip.stride
                            duration: dateTextClip.stride * 12
                            easing.type: Easing.Linear
                        }
                        onRunningChanged: {
                            if (!running) dateTextClip.offset = 0
                        }
                    }

                    Text {
                        id: dateTextA
                        x: dateTextClip.overflows ? dateTextClip.offset : 0
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.todayFullLabel
                        color: Theme.text

                        font {
                            family: Theme.fontFamily
                            pixelSize: Theme.fontSizeDisplay
                        }

                        onTextChanged: dateTextClip.offset = 0
                    }

                    Text {
                        x: dateTextClip.offset + dateTextClip.stride
                        anchors.verticalCenter: parent.verticalCenter
                        visible: dateTextClip.overflows
                        text: dateTextA.text
                        color: dateTextA.color
                        font: dateTextA.font
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.copyText(root.todayFullLabel, I18n.t("common.calendar.date_copied", "Fecha copiada"))
                    }
                }
            }

            // Clima Actual (Distribución: Icono + Temp Grande arriba, Condición + Rango abajo)
            Item {
                id: curWeatherBox
                visible: SidePanelConfig.showWeatherHeader && WeatherConfig.enabled
                implicitWidth: curWeatherCol.implicitWidth
                implicitHeight: curWeatherCol.implicitHeight
                Layout.alignment: Qt.AlignVCenter

                ColumnLayout {
                    id: curWeatherCol
                    anchors.fill: parent
                    spacing: 2

                    // Fila Superior: Icono + Temperatura Grande
                    RowLayout {
                        spacing: 8
                        Layout.alignment: Qt.AlignLeft

                        Image {
                            width: Math.round(44 * Theme.fontSizeScale)
                            height: Math.round(44 * Theme.fontSizeScale)
                            sourceSize: Qt.size(width, height)
                            source: WeatherService.iconPath
                            layer.enabled: !WeatherConfig.useColoredIcons
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: curWeatherHover.hovered ? Theme.accent : Theme.text
                            }
                        }

                        Text {
                            text: Math.round(WeatherService.currentTemp) + "°"
                            color: Theme.text
                            font {
                                family: Theme.fontFamilyDisplay
                                pixelSize: Math.round(44 * Theme.fontSizeScale)
                                weight: Font.Bold
                            }
                            Layout.alignment: Qt.AlignVCenter
                        }
                    }

                    // Condición Meteorológica
                    Text {
                        text: WeatherService.conditionText
                        color: Theme.muted
                        font {
                            family: Theme.fontFamily
                            pixelSize: Theme.fontSizeSmall
                        }
                        elide: Text.ElideRight
                        Layout.maximumWidth: 160
                    }

                    // Rango Térmico Mín / Máx
                    Text {
                        text: Math.round(WeatherService.tempMin) + "°  /  " + Math.round(WeatherService.tempMax) + "°"
                        color: root.accentTextColor
                        font {
                            family: Theme.fontFamilyMonospace
                            pixelSize: Theme.fontSizeSmall
                            bold: true
                        }
                    }
                }

                MouseArea {
                    id: curWeatherHover
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: WeatherService.refresh()
                }
            }
        }

        // ── SECCIÓN DEL CALENDARIO (SIN FONDO DE TARJETA) ───────────────────
        Item {
            id: calendarCard

            Layout.fillWidth: true
            implicitHeight: calendarCol.implicitHeight

            ColumnLayout {
                id: calendarCol

                spacing: 12

                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                }

                // Header de Navegación del Mes
                RowLayout {
                    Layout.fillWidth: true

                    Item {
                        width: 24
                        height: 24

                        Image {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: Theme.iconsPath + "chevron-left.svg"
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true

                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: root.accentTextColor
                            }

                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.goPrev()
                        }

                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: root.monthNames[root.displayMonth] + "  " + root.displayYear
                        color: Theme.text

                        font {
                            family: Theme.fontFamily
                            pixelSize: Math.round(15 * Theme.fontSizeScale)
                            bold: true
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.goToday()
                        }

                    }

                    Item {
                        width: 24
                        height: 24

                        Image {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: Theme.iconsPath + "chevron-right.svg"
                            sourceSize: Qt.size(16, 16)
                            layer.enabled: true

                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: root.accentTextColor
                            }

                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.goNext()
                        }

                    }

                }

                // Área de Días Clipeada
                Item {
                    Layout.fillWidth: true
                    implicitHeight: slideContent.implicitHeight
                    clip: true

                    MouseArea {
                        anchors.fill: parent
                        onWheel: (wheel) => {
                            var dx = wheel.angleDelta.x;
                            var dy = wheel.angleDelta.y;
                            var delta = Math.abs(dx) >= Math.abs(dy) ? -dx : dy;
                            if (delta > 0)
                                root.goNext();
                            else if (delta < 0)
                                root.goPrev();
                        }
                    }

                    Column {
                        id: slideContent

                        width: parent.width
                        spacing: 6

                        // Cabecera Días de la Semana (LU, MA, MI, JU, VI, SA, DO)
                        Row {
                            spacing: 0

                            Repeater {
                                model: root.dayNames

                                Text {
                                    width: calendarCard.width / 7
                                    horizontalAlignment: Text.AlignHCenter
                                    text: modelData
                                    color: root.accentTextColor

                                    font {
                                        family: Theme.fontFamily
                                        pixelSize: Theme.fontSizeBodySecondary
                                        bold: true
                                    }

                                }

                            }

                        }

                        // Grid de Días (42 celdas)
                        Grid {
                            id: dayGrid

                            property int offset: root.firstWeekday(root.displayYear, root.displayMonth)
                            property int numDays: root.daysInMonth(root.displayYear, root.displayMonth)
                            property int prevDays: root.daysInPrevMonth(root.displayYear, root.displayMonth)

                            columns: 7
                            spacing: 0

                            Repeater {
                                model: 42

                                Item {
                                    property bool isPrev: index < dayGrid.offset
                                    property bool isNext: index >= dayGrid.offset + dayGrid.numDays
                                    property bool isCurrent: !isPrev && !isNext
                                    property int dayNum: {
                                        if (isPrev)
                                            return dayGrid.prevDays - dayGrid.offset + 1 + index;

                                        if (isNext)
                                            return index - dayGrid.offset - dayGrid.numDays + 1;

                                        return index - dayGrid.offset + 1;
                                    }
                                    property bool isToday: isCurrent && dayNum === root.today.getDate() && root.displayMonth === root.today.getMonth() && root.displayYear === root.today.getFullYear()

                                    width: calendarCard.width / 7
                                    height: 32

                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 26
                                        height: 26
                                        radius: 8
                                        visible: isToday
                                        color: Theme.accent
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: dayNum
                                        color: isToday ? Theme.textOn(Theme.accent) : isCurrent ? Theme.text : Theme.muted

                                        font {
                                            family: Theme.fontFamily
                                            pixelSize: Theme.fontSizeSubheading
                                            bold: isToday
                                        }

                                    }

                                }

                            }

                        }

                    }

                }

            }

        }

        // ── SECCIÓN INFERIOR: PRONÓSTICO SEMANAL DE 7 DÍAS (ELEMENTOS SUELTOS) ──
        Item {
            id: forecastContainer
            visible: SidePanelConfig.showWeatherForecast && WeatherConfig.enabled
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            ColumnLayout {
                anchors.fill: parent
                spacing: 8

                // Cabecera del Pronóstico
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Image {
                        width: 20
                        height: 20
                        sourceSize: Qt.size(20, 20)
                        source: Theme.iconsPath + "weather/" + (WeatherConfig.useColoredIcons ? "colored/" : "") + "partly-cloudy-day.svg"
                        layer.enabled: !WeatherConfig.useColoredIcons
                        layer.effect: MultiEffect {
                            colorization: 1.0
                            colorizationColor: Theme.accent
                        }
                    }

                    Text {
                        text: I18n.t("common.calendar.weekly_forecast", "Pronóstico semanal")
                        color: Theme.text
                        font {
                            family: Theme.fontFamily
                            pixelSize: Math.round(15 * Theme.fontSizeScale)
                            bold: true
                        }
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        text: WeatherService.cityName || WeatherConfig.cityName
                        color: Theme.muted
                        font {
                            family: Theme.fontFamily
                            pixelSize: Math.round(13 * Theme.fontSizeScale)
                        }
                        elide: Text.ElideRight
                        visible: text.length > 0
                    }
                }

                // Placeholder cuando no hay pronóstico cargado
                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    visible: forecastList.count === 0

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 8

                        Image {
                            Layout.alignment: Qt.AlignHCenter
                            width: 36
                            height: 36
                            sourceSize: Qt.size(36, 36)
                            source: Theme.iconsPath + "weather/" + (WeatherConfig.useColoredIcons ? "colored/" : "") + "cloud.svg"
                            layer.enabled: !WeatherConfig.useColoredIcons
                            layer.effect: MultiEffect {
                                colorization: 1.0
                                colorizationColor: Theme.muted
                            }
                            opacity: 0.6
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: WeatherService.isLoading ? I18n.t("common.calendar.weather_loading", "Cargando clima…") : I18n.t("common.states.no_internet", "Sin conexión")
                            color: Theme.muted
                            font {
                                family: Theme.fontFamily
                                pixelSize: Theme.fontSizeSmall
                            }
                        }
                    }
                }

                // Lista de los 7 días
                ListView {
                    id: forecastList
                    visible: count > 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    reuseItems: true
                    boundsBehavior: Flickable.StopAtBounds
                    model: WeatherService.dailyForecast
                    spacing: 4

                    delegate: Rectangle {
                        id: dayRow
                        width: forecastList.width
                        height: Math.max(36, Math.min(44, (forecastList.height - (6 * forecastList.spacing)) / 7))
                        radius: 10
                        color: rowHover.hovered ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.12) : "transparent"

                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 120 }
                        }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            spacing: 10

                            // Nombre del Día (Hoy, Dom, Lun...)
                            Text {
                                Layout.preferredWidth: 48
                                text: modelData.day
                                color: index === 0 ? root.accentTextColor : Theme.text
                                font {
                                    family: Theme.fontFamily
                                    pixelSize: Math.round(14 * Theme.fontSizeScale)
                                    bold: index === 0
                                }
                            }

                            // Icono del tiempo
                            Image {
                                width: 26
                                height: 26
                                sourceSize: Qt.size(26, 26)
                                source: Theme.iconsPath + "weather/" + (WeatherConfig.useColoredIcons ? "colored/" : "") + modelData.icon
                                layer.enabled: !WeatherConfig.useColoredIcons
                                layer.effect: MultiEffect {
                                    colorization: 1.0
                                    colorizationColor: index === 0 ? root.accentTextColor : Theme.text
                                }
                            }

                            // Condición Meteorológica en Texto
                            Text {
                                Layout.fillWidth: true
                                text: modelData.desc
                                color: Theme.muted
                                font {
                                    family: Theme.fontFamily
                                    pixelSize: Math.round(13 * Theme.fontSizeScale)
                                }
                                elide: Text.ElideRight
                            }

                            // Rango de Temperatura Mín - Máx
                            RowLayout {
                                spacing: 6

                                Text {
                                    text: modelData.min + "°"
                                    color: Theme.muted
                                    font {
                                        family: Theme.fontFamilyMonospace
                                        pixelSize: Math.round(13 * Theme.fontSizeScale)
                                    }
                                }

                                Rectangle {
                                    width: 40
                                    height: 5
                                    radius: 2.5
                                    color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.3)

                                    Rectangle {
                                        anchors.right: parent.right
                                        width: Math.max(8, Math.min(40, ((modelData.max - modelData.min) / 15) * 40))
                                        height: parent.height
                                        radius: 2.5
                                        color: Theme.accent
                                    }
                                }

                                Text {
                                    text: modelData.max + "°"
                                    color: Theme.text
                                    font {
                                        family: Theme.fontFamilyMonospace
                                        pixelSize: Math.round(13 * Theme.fontSizeScale)
                                        bold: true
                                    }
                                }
                            }
                        }

                        MouseArea {
                            id: rowHover
                            anchors.fill: parent
                            hoverEnabled: true
                        }
                    }
                }
            }
        }

        // Espaciador si el pronóstico está desactivado
        Item {
            Layout.fillHeight: true
            visible: !forecastContainer.visible
        }
    }
}
