// DateTimeManager.qml — vista del módulo "Fecha y hora".
//
// Tab 0 (Fecha y hora): calendario + reloj + switch NTP.
//   Con NTP off → fecha y hora editables (TextField + StepBtn ±1m).
// Tab 1 (Zona horaria): mapa mundi + marker + dropdowns región/ciudad.
//
// Stage + Aplicar único. Cancelar / sudo cancelado → reset al estado actual.

import "."
import ".."
import "../assets/TzBoundaries.js" as TzBoundaries
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import quickshell 1.0

Item {
    id: root

    // 0 = fecha y hora, 1 = zona horaria
    property int activeTab: 0

    // ── Estado pending (espejo editable de DateTimeState) ───────────────
    property bool pendingNtp: DateTimeState.ntpEnabled
    property var  pendingMoment: new Date()
    property string pendingTz: DateTimeState.timezone
    property string pendingRegion: ""

    // Verdadero si el usuario tocó el switch aunque el estado neto sea el mismo.
    // Necesario para habilitar Apply cuando off→...→on sin apply intermedio.
    property bool _ntpWasToggled: false

    // Binding nativo a DateTimeState.timezone — más fiable que Connections para
    // detectar el primer valor async (el singleton puede haber emitido la señal
    // antes de que Connections esté conectado en el ciclo del Loader).
    readonly property string tzSyncWatch: DateTimeState.timezone
    onTzSyncWatchChanged: {
        if (root.pendingRegion === "" || !root.hasChanges) {
            root.pendingTz = DateTimeState.timezone
            var s = root.pendingTz.indexOf("/")
            root.pendingRegion = s > 0 ? root.pendingTz.substring(0, s) : root.pendingTz
        }
    }

    // Navegación del calendario (independiente)
    property int displayYear:  (new Date()).getFullYear()
    property int displayMonth: (new Date()).getMonth()

    // Reloj visual (Timer 1s)
    property var systemNow: new Date()

    readonly property var monthNames: I18n.tArr("common.calendar.months_title")
    readonly property var dayNames:   I18n.tArr("common.calendar.days_short_mon_first")

    function firstWeekday(y, m)  { return (new Date(y, m, 1).getDay() + 6) % 7 }
    function daysInMonth(y, m)   { return new Date(y, m + 1, 0).getDate() }
    function daysInPrevMonth(y,m){ return new Date(y, m, 0).getDate() }
    function pad2(n) { return (n < 10 ? "0" : "") + n }

    function nearestTz(lat, lng) {
        var coords = DateTimeState.tzCoords
        var best = null
        var bestDist = 1e18
        for (var tz in coords) {
            var c = coords[tz]
            var dlat = c.lat - lat
            var dlng = c.lng - lng
            var d = dlat * dlat + dlng * dlng
            if (d < bestDist) { bestDist = d; best = tz }
        }
        return best
    }

    readonly property var displayMoment: pendingNtp ? systemNow : pendingMoment

    readonly property bool hasChanges: {
        if (root._ntpWasToggled) return true
        if (pendingNtp !== DateTimeState.ntpEnabled) return true
        if (pendingTz !== "" && pendingTz !== DateTimeState.timezone) return true
        if (!pendingNtp) {
            var n = systemNow
            if (pendingMoment.getFullYear() !== n.getFullYear()) return true
            if (pendingMoment.getMonth()    !== n.getMonth())    return true
            if (pendingMoment.getDate()     !== n.getDate())     return true
            if (pendingMoment.getHours()    !== n.getHours())    return true
            if (pendingMoment.getMinutes()  !== n.getMinutes())  return true
        }
        return false
    }

    function resetPending() {
        pendingNtp = DateTimeState.ntpEnabled
        pendingMoment = new Date()
        pendingTz = DateTimeState.timezone
        var slash = pendingTz.indexOf("/")
        pendingRegion = slash > 0 ? pendingTz.substring(0, slash) : pendingTz
        var n = new Date()
        displayYear  = n.getFullYear()
        displayMonth = n.getMonth()
        _ntpWasToggled = false
    }

    function applyPending() {
        var dt = ""
        if (!pendingNtp) {
            var p = pendingMoment
            dt = p.getFullYear() + "-" + pad2(p.getMonth() + 1) + "-" + pad2(p.getDate())
               + " " + pad2(p.getHours()) + ":" + pad2(p.getMinutes()) + ":00"
        }
        DateTimeState.applyChanges(pendingNtp, pendingTz, dt, _ntpWasToggled && pendingNtp)
    }

    Component.onCompleted: resetPending()

    Connections {
        target: DateTimeState
        function onNtpEnabledChanged()  { if (!root.hasChanges) root.pendingNtp = DateTimeState.ntpEnabled }
        function onTimezoneChanged()    { if (root.pendingRegion === "" || !root.hasChanges) { root.pendingTz = DateTimeState.timezone; var s = root.pendingTz.indexOf("/"); root.pendingRegion = s > 0 ? root.pendingTz.substring(0, s) : root.pendingTz } }
        function onApplyFailed(_r)      { root.resetPending() }
        function onApplySucceeded()     {
            root._ntpWasToggled = false
            root.pendingMoment = new Date()
            var n = root.pendingMoment
            root.displayYear  = n.getFullYear()
            root.displayMonth = n.getMonth()
        }
    }

    Timer {
        interval: 1000; running: true; repeat: true
        onTriggered: {
            root.systemNow = new Date()
            if (root.pendingNtp) root.pendingMoment = root.systemNow
        }
    }

    // ───────────────────────────────────────────────────────────────────
    // Layout principal
    // ───────────────────────────────────────────────────────────────────
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 0
        spacing: 10

        // ── Título ────────────────────────────────────────────────────
        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: 2
            Layout.bottomMargin: 6
            spacing: 4

            Text {
                text: I18n.t("config.datetime.title")
                color: Theme.text
                font { pixelSize: 22; bold: true; family: Theme.fontFamilyDisplay }
            }
            Text {
                text: I18n.t("config.datetime.subtitle")
                color: Theme.muted
                font { pixelSize: 11; family: Theme.fontFamily }
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
            }
        }

        // ── Tabs ──────────────────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            TabPill {
                Layout.fillWidth: true
                label: I18n.t("config.datetime.tab_datetime")
                active: root.activeTab === 0
                onClicked: root.activeTab = 0
            }
            TabPill {
                Layout.fillWidth: true
                label: I18n.t("config.datetime.tab_timezone")
                active: root.activeTab === 1
                onClicked: root.activeTab = 1
            }
        }

        // Separador horizontal
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            Layout.topMargin: 2
            Layout.bottomMargin: 2
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
        }

        // ── Body switcher ─────────────────────────────────────────────
        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: root.activeTab

            // ═══════════════════════════════════════════════════════
            // Tab 0 — Fecha y hora
            // ═══════════════════════════════════════════════════════
            RowLayout {
                spacing: 14

                // ── Calendario ────────────────────────────────────
                Rectangle {
                    Layout.preferredWidth: 340
                    Layout.fillHeight: true
                    radius: 14
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    border.width: 1

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 8

                        // Cabecera mes
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.bottomMargin: 4

                            Item {
                                width: 22; height: 22
                                Image {
                                    id: chevL
                                    anchors.fill: parent
                                    source: Theme.iconsPath + "chevron-left.svg"
                                    sourceSize: Qt.size(22, 22)
                                    layer.enabled: true
                                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (root.displayMonth === 0) {
                                            root.displayMonth = 11
                                            root.displayYear  -= 1
                                        } else {
                                            root.displayMonth -= 1
                                        }
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: root.monthNames[root.displayMonth] + "  " + root.displayYear
                                color: Theme.text
                                font { family: Theme.fontFamily; pixelSize: 14; bold: true }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        var n = new Date()
                                        root.displayMonth = n.getMonth()
                                        root.displayYear  = n.getFullYear()
                                    }
                                }
                            }

                            Item {
                                width: 22; height: 22
                                Image {
                                    id: chevR
                                    anchors.fill: parent
                                    source: Theme.iconsPath + "chevron-right.svg"
                                    sourceSize: Qt.size(22, 22)
                                    layer.enabled: true
                                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (root.displayMonth === 11) {
                                            root.displayMonth = 0
                                            root.displayYear  += 1
                                        } else {
                                            root.displayMonth += 1
                                        }
                                    }
                                }
                            }
                        }

                        // Nombres de días
                        Row {
                            Layout.fillWidth: true
                            spacing: 0
                            property real cellW: width / 7
                            Repeater {
                                model: root.dayNames
                                Text {
                                    required property var modelData
                                    width: parent.cellW
                                    horizontalAlignment: Text.AlignHCenter
                                    text: modelData
                                    color: Theme.muted
                                    font { family: Theme.fontFamily; pixelSize: 10; bold: true; letterSpacing: 1.0 }
                                }
                            }
                        }

                        // Grid 42 celdas
                        Grid {
                            id: dayGrid
                            Layout.fillWidth: true
                            columns: 7
                            spacing: 0

                            property real cellW: width / 7
                            property int offset:   root.firstWeekday(root.displayYear, root.displayMonth)
                            property int numDays:  root.daysInMonth(root.displayYear, root.displayMonth)
                            property int prevDays: root.daysInPrevMonth(root.displayYear, root.displayMonth)

                            Repeater {
                                model: 42
                                Item {
                                    id: cell
                                    required property int index
                                    width:  dayGrid.cellW
                                    height: 32

                                    property bool isPrev: index < dayGrid.offset
                                    property bool isNext: index >= dayGrid.offset + dayGrid.numDays
                                    property bool isCurrent: !isPrev && !isNext

                                    property int dayNum: {
                                        if (isPrev) return dayGrid.prevDays - dayGrid.offset + 1 + index
                                        if (isNext) return index - dayGrid.offset - dayGrid.numDays + 1
                                        return index - dayGrid.offset + 1
                                    }

                                    property bool isToday: isCurrent
                                        && dayNum === root.systemNow.getDate()
                                        && root.displayMonth === root.systemNow.getMonth()
                                        && root.displayYear  === root.systemNow.getFullYear()

                                    property bool isPicked: !root.pendingNtp
                                        && isCurrent
                                        && dayNum === root.pendingMoment.getDate()
                                        && root.displayMonth === root.pendingMoment.getMonth()
                                        && root.displayYear  === root.pendingMoment.getFullYear()

                                    Rectangle {
                                        anchors.centerIn: parent
                                        width: 28; height: 28
                                        radius: 8
                                        visible: cell.isToday || cell.isPicked
                                        color: cell.isToday ? Theme.accent : "transparent"
                                        border.color: cell.isPicked && !cell.isToday ? Theme.accent : "transparent"
                                        border.width: 1.5
                                    }

                                    Text {
                                        anchors.centerIn: parent
                                        text: cell.dayNum
                                        color: cell.isToday   ? Theme.color0
                                             : cell.isPicked  ? Theme.accent
                                             : cell.isCurrent ? Theme.text
                                             : Theme.muted
                                        font { family: Theme.fontFamily; pixelSize: 12; bold: cell.isToday || cell.isPicked }
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: !root.pendingNtp && cell.isCurrent ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        enabled: !root.pendingNtp && cell.isCurrent
                                        onClicked: {
                                            var p = new Date(root.pendingMoment)
                                            p.setFullYear(root.displayYear)
                                            p.setMonth(root.displayMonth)
                                            p.setDate(cell.dayNum)
                                            root.pendingMoment = p
                                        }
                                    }
                                }
                            }
                        }

                        Item { Layout.fillHeight: true }

                        // Pie: fecha como texto o TextField
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Image {
                                width: 12; height: 12
                                sourceSize: Qt.size(12, 12)
                                source: Theme.iconsPath + "calendar.svg"
                                layer.enabled: true
                                layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                            }

                            // Texto muted (NTP on)
                            Text {
                                visible: root.pendingNtp
                                text: root.displayMoment.getDate() + "/" + (root.displayMoment.getMonth() + 1) + "/" + root.displayMoment.getFullYear()
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: 12 }
                                Layout.fillWidth: true
                            }

                            // TextField editable (NTP off)
                            Rectangle {
                                visible: !root.pendingNtp
                                Layout.fillWidth: true
                                implicitHeight: 28
                                radius: 6
                                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 1)
                                border.color: dateInput.activeFocus
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                border.width: 1
                                Behavior on border.color {
                                    enabled: !GamemodeService.gamemodeActive
                                     ColorAnimation { duration: 120 } }

                                TextInput {
                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.RightButton
                                        onClicked: (mouse) => {
                                            if (mouse.button === Qt.RightButton) {
                                                sharedContextMenu.open(parent)
                                            }
                                        }
                                    }
                                    id: dateInput
                                    anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.text
                                    font { pixelSize: 12; family: Theme.fontFamily }
                                    clip: true
                                    selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                                    selectedTextColor: Theme.text
                                    cursorDelegate: Component {
                                        Rectangle {
                                            width: 3; radius: 1.5
                                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                        }
                                    }
                                    text: root.pendingMoment.getDate() + "/" + (root.pendingMoment.getMonth() + 1) + "/" + root.pendingMoment.getFullYear()
                                    onEditingFinished: {
                                        var m = text.match(/^\s*(\d{1,2})\s*\/\s*(\d{1,2})\s*\/\s*(\d{2,4})\s*$/)
                                        if (!m) { text = Qt.binding(function(){ return root.pendingMoment.getDate() + "/" + (root.pendingMoment.getMonth() + 1) + "/" + root.pendingMoment.getFullYear() }); return }
                                        var d = parseInt(m[1], 10), mo = parseInt(m[2], 10) - 1, y = parseInt(m[3], 10)
                                        if (y < 100) y += 2000
                                        var p = new Date(root.pendingMoment)
                                        p.setFullYear(y); p.setMonth(mo); p.setDate(d)
                                        root.pendingMoment = p
                                        root.displayYear = y
                                        root.displayMonth = mo
                                    }
                                }
                            }
                        }
                    }
                }

                // ── Reloj ─────────────────────────────────────────
                Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 14
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    border.width: 1

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 16
                        spacing: 10

                        Item { Layout.fillHeight: true }

                        // Reloj grande
                        RowLayout {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 0

                            Text {
                                text: root.pad2(root.displayMoment.getHours()) + ":" + root.pad2(root.displayMoment.getMinutes())
                                color: Theme.text
                                font { family: Theme.fontFamilyDisplay; pixelSize: 64; bold: true }
                                Layout.alignment: Qt.AlignVCenter
                            }
                            Text {
                                text: ":" + root.pad2(root.systemNow.getSeconds())
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: 22 }
                                Layout.alignment: Qt.AlignVCenter
                                bottomPadding: 8
                            }
                        }

                        // Hora como texto o editable
                        RowLayout {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 8

                            // Solo lectura (NTP on)
                            Text {
                                visible: root.pendingNtp
                                text: root.pad2(root.displayMoment.getHours()) + ":" + root.pad2(root.displayMoment.getMinutes())
                                color: Theme.muted
                                font { family: Theme.fontFamily; pixelSize: 13 }
                            }

                            // Editor (NTP off)
                            StepBtn {
                                visible: !root.pendingNtp
                                label: "−"
                                onClicked: {
                                    var p = new Date(root.pendingMoment)
                                    p.setMinutes(p.getMinutes() - 1)
                                    root.pendingMoment = p
                                }
                            }
                            Rectangle {
                                visible: !root.pendingNtp
                                Layout.preferredWidth: 84
                                Layout.preferredHeight: 30
                                radius: 8
                                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 1)
                                border.color: timeInput.activeFocus
                                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                                    : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                border.width: 1
                                Behavior on border.color {
                                    enabled: !GamemodeService.gamemodeActive
                                     ColorAnimation { duration: 120 } }

                                TextInput {
                                    MouseArea {
                                        anchors.fill: parent
                                        acceptedButtons: Qt.RightButton
                                        onClicked: (mouse) => {
                                            if (mouse.button === Qt.RightButton) {
                                                sharedContextMenu.open(parent)
                                            }
                                        }
                                    }
                                    id: timeInput
                                    anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                                    horizontalAlignment: TextInput.AlignHCenter
                                    verticalAlignment: TextInput.AlignVCenter
                                    color: Theme.text
                                    font { pixelSize: 13; family: Theme.fontFamily }
                                    clip: true
                                    selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.38)
                                    selectedTextColor: Theme.text
                                    cursorDelegate: Component {
                                        Rectangle {
                                            width: 3; radius: 1.5
                                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                        }
                                    }
                                    text: root.pad2(root.pendingMoment.getHours()) + ":" + root.pad2(root.pendingMoment.getMinutes())
                                    onEditingFinished: {
                                        var m = text.match(/^\s*(\d{1,2})\s*:\s*(\d{1,2})\s*$/)
                                        if (!m) { text = Qt.binding(function(){ return root.pad2(root.pendingMoment.getHours()) + ":" + root.pad2(root.pendingMoment.getMinutes()) }); return }
                                        var h = Math.max(0, Math.min(23, parseInt(m[1], 10)))
                                        var mi = Math.max(0, Math.min(59, parseInt(m[2], 10)))
                                        var p = new Date(root.pendingMoment)
                                        p.setHours(h); p.setMinutes(mi); p.setSeconds(0)
                                        root.pendingMoment = p
                                    }
                                }
                            }
                            StepBtn {
                                visible: !root.pendingNtp
                                label: "+"
                                onClicked: {
                                    var p = new Date(root.pendingMoment)
                                    p.setMinutes(p.getMinutes() + 1)
                                    root.pendingMoment = p
                                }
                            }
                        }

                        Item { Layout.fillHeight: true }

                        // Switch NTP
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 56
                            radius: 10
                            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                            border.width: 1

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 12
                                anchors.rightMargin: 12
                                spacing: 10

                                Text {
                                    Layout.fillWidth: true
                                    text: I18n.t("config.datetime.sync_auto")
                                    color: Theme.text
                                    font { family: Theme.fontFamily; pixelSize: 12 }
                                    wrapMode: Text.WordWrap
                                }

                                Rectangle {
                                    width: 38; height: 20; radius: 10
                                    color: root.pendingNtp
                                        ? Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.75)
                                        : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.4)
                                    Behavior on color {
                                        enabled: !GamemodeService.gamemodeActive
                                         ColorAnimation { duration: 200 } }
                                    Rectangle {
                                        width: 14; height: 14; radius: 7; color: Theme.text
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: root.pendingNtp ? parent.width - width - 3 : 3
                                        Behavior on x {
                                            enabled: !GamemodeService.gamemodeActive
                                             NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (root.pendingNtp) root.pendingMoment = new Date(root.systemNow)
                                            root.pendingNtp = !root.pendingNtp
                                            root._ntpWasToggled = true
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ═══════════════════════════════════════════════════════
            // Tab 1 — Zona horaria
            // ═══════════════════════════════════════════════════════
            ColumnLayout {
                spacing: 12

                // ── Mapa ──────────────────────────────────────────
                Rectangle {
                    id: mapBox
                    Layout.fillWidth: true
                    Layout.preferredHeight: 300
                    radius: 14
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.04), 1)
                    border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    border.width: 1
                    clip: true

                    property real mapZoom: 1.0
                    property real mapOffX: 0.0
                    property real mapOffY: 0.0
                    readonly property real minZoom: 1.0
                    readonly property real maxZoom: 8.0
                    readonly property var coords: DateTimeState.tzCoords[root.pendingTz] || null

                    function clampOffset() {
                        mapOffX = Math.max(width  * (1 - mapZoom), Math.min(0, mapOffX))
                        mapOffY = Math.max(height * (1 - mapZoom), Math.min(0, mapOffY))
                    }

                    // Mapa sin scale en el contenedor: el Image se posiciona y dimensiona
                    // directamente en coordenadas pantalla para que Qt rasterice el SVG
                    // al tamaño visual exacto (sin doble-escalado que causa pixelado).
                    Item {
                        id: mapTransform
                        anchors.fill: parent

                        // Dimensiones reales del mapa en pantalla (incluye zoom)
                        readonly property real scaledW: mapBox.width  * mapBox.mapZoom
                        readonly property real scaledH: mapBox.height * mapBox.mapZoom

                        // Coordenadas del área pintada del SVG dentro del Image (letterbox)
                        readonly property real aspectRatio: (scaledW - 20 * mapBox.mapZoom) > 0
                            ? Math.min(1.0, (scaledH - 20 * mapBox.mapZoom) / (scaledW - 20 * mapBox.mapZoom) * (mapBox.width / mapBox.height))
                            : 1.0
                        readonly property real paintedW: worldMap.paintedWidth
                        readonly property real paintedH: worldMap.paintedHeight

                        // Esquina superior-izquierda del área pintada en coordenadas pantalla.
                        // worldMap.x/y ya incluyen mapOffX/Y → no sumar de nuevo.
                        readonly property real imgX: worldMap.x + (worldMap.width  - worldMap.paintedWidth)  / 2
                        readonly property real imgY: worldMap.y + (worldMap.height - worldMap.paintedHeight) / 2

                        Image {
                            id: worldMap
                            // Posición y tamaño en coordenadas pantalla (sin scale del padre)
                            x: mapBox.mapOffX + 10 * mapBox.mapZoom
                            y: mapBox.mapOffY + 10 * mapBox.mapZoom
                            width:  mapTransform.scaledW - 20 * mapBox.mapZoom
                            height: mapTransform.scaledH - 20 * mapBox.mapZoom
                            source: Theme.iconsPath + "world-map.svg"
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            asynchronous: false
                            cache: false
                            // Rasterizar el SVG exactamente al tamaño visual en pantalla → sin pixelado
                            sourceSize.width:  Math.ceil(width)
                            sourceSize.height: Math.ceil(height)
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.color7 }
                        }

                        // Marker: posición en coordenadas pantalla, tamaño fijo 22 px
                        Image {
                            id: marker
                            visible: mapBox.coords !== null && worldMap.paintedWidth > 0
                            width:  22
                            height: 22
                            source: Theme.iconsPath + "location.svg"
                            sourceSize: Qt.size(22, 22)
                            x: mapTransform.imgX + (mapBox.coords ? (mapBox.coords.lng + 180) / 360 * worldMap.paintedWidth  - width  / 2 : 0)
                            y: mapTransform.imgY + (mapBox.coords ? (90 - mapBox.coords.lat) / 180 * worldMap.paintedHeight - height      : 0)
                            Behavior on x {
                                enabled: !GamemodeService.gamemodeActive
                                 NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                            Behavior on y {
                                enabled: !GamemodeService.gamemodeActive
                                 NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                            layer.enabled: true
                            layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.accent }
                        }
                    }

                    // ── Canvas de polígonos de zonas horarias ─────────────
                    Canvas {
                        id: tzCanvas
                        anchors.fill: parent

                        // Colores del tema (cambiar aquí fuerza repaint)
                        property color cBorder:    Qt.rgba(Theme.text.r,   Theme.text.g,   Theme.text.b,   1)
                        property color cHover:     Qt.rgba(Theme.text.r,   Theme.text.g,   Theme.text.b,   1)
                        property color cFill:      Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 1)
                        property string hoveredTz: ""
                        property var tzFeatures:   []

                        onCBorderChanged:   requestPaint()
                        onCHoverChanged:    requestPaint()
                        onCFillChanged:     requestPaint()
                        onHoveredTzChanged: requestPaint()
                        Connections { target: root; function onPendingTzChanged() { tzCanvas.requestPaint() } }
                        Connections {
                            target: mapBox
                            function onMapZoomChanged() { tzCanvas.requestPaint() }
                        }
                        Connections {
                            target: worldMap
                            function onXChanged()             { tzCanvas.requestPaint() }
                            function onYChanged()             { tzCanvas.requestPaint() }
                            function onPaintedWidthChanged()  { tzCanvas.requestPaint() }
                            function onPaintedHeightChanged() { tzCanvas.requestPaint() }
                            function onStatusChanged() {
                                if (worldMap.status === Image.Ready) tzCanvas.requestPaint()
                            }
                        }

                        Component.onCompleted: {
                            // Carga directa desde el módulo JS (sin XHR → sin restricciones de Qt)
                            tzCanvas.tzFeatures = TzBoundaries.data
                            console.log("[tzCanvas] Loaded", tzCanvas.tzFeatures.length, "tz features")
                            tzCanvas.requestPaint()
                        }

                        // lng/lat → píxeles locales al mapBox
                        function lx(lng) {
                            var ix = worldMap.x + (worldMap.width - worldMap.paintedWidth) / 2
                            return ix + (lng + 180) / 360 * worldMap.paintedWidth
                        }
                        function ly(lat) {
                            var iy = worldMap.y + (worldMap.height - worldMap.paintedHeight) / 2
                            return iy + (90 - lat) / 180 * worldMap.paintedHeight
                        }

                        // Añade los anillos de una feature al path actual
                        function addPath(ctx, feat) {
                            var polys = feat.type === 'Polygon' ? [feat.coords] : feat.coords
                            for (var pi = 0; pi < polys.length; pi++) {
                                var rings = polys[pi]
                                for (var ri = 0; ri < rings.length; ri++) {
                                    var ring = rings[ri]
                                    if (ring.length < 2) continue
                                    ctx.moveTo(lx(ring[0][0]), ly(ring[0][1]))
                                    for (var vi = 1; vi < ring.length; vi++)
                                        ctx.lineTo(lx(ring[vi][0]), ly(ring[vi][1]))
                                    ctx.closePath()
                                }
                            }
                        }

                        // Ray-casting point-in-ring
                        function inRing(px, py, ring) {
                            var inside = false
                            for (var i = 0, j = ring.length - 1; i < ring.length; j = i++) {
                                var xi = lx(ring[i][0]), yi = ly(ring[i][1])
                                var xj = lx(ring[j][0]), yj = ly(ring[j][1])
                                if (((yi > py) !== (yj > py)) && px < (xj-xi)*(py-yi)/(yj-yi)+xi)
                                    inside = !inside
                            }
                            return inside
                        }

                        // Devuelve el tzid del polígono que contiene (px, py)
                        function tzAt(px, py) {
                            var feats = tzFeatures
                            for (var fi = 0; fi < feats.length; fi++) {
                                var f = feats[fi]
                                var polys = f.type === 'Polygon' ? [f.coords] : f.coords
                                for (var pi = 0; pi < polys.length; pi++) {
                                    var rings = polys[pi]
                                    if (!rings || !rings.length) continue
                                    if (!inRing(px, py, rings[0])) continue
                                    var hole = false
                                    for (var ri = 1; ri < rings.length; ri++)
                                        if (inRing(px, py, rings[ri])) { hole = true; break }
                                    if (!hole) return f.id
                                }
                            }
                            return ""
                        }

                        function css(c, a) {
                            return "rgba("+Math.round(c.r*255)+","+Math.round(c.g*255)+","+Math.round(c.b*255)+","+a+")"
                        }

                        onPaint: {
                            var ctx = getContext("2d")
                            ctx.clearRect(0, 0, width, height)
                            var feats = tzFeatures
                            if (!feats || !feats.length || worldMap.paintedWidth <= 0) return
                            var selId = root.pendingTz
                            var hovId = hoveredTz

                            // Opacidad de fronteras no-seleccionadas según zoom.
                            // zoomPct: 0 = sin zoom (mapZoom=1), 1 = zoom máximo (mapZoom=8)
                            // Aparecen gradualmente entre 0% y 50% de zoom; ocultas por debajo.
                            var zoomPct = (mapBox.mapZoom - 1.0) / (mapBox.maxZoom - 1.0)
                            var fadeStart = 0.0   // empieza a aparecer desde zoom 0%
                            var fadeEnd   = 0.5   // completamente visible al 50% de zoom
                            var otherAlpha = Math.max(0.0, Math.min(1.0,
                                (zoomPct - fadeStart) / (fadeEnd - fadeStart)
                            ))

                            // Paso 1: fronteras de zonas NO seleccionadas (alpha controlado por zoom)
                            if (otherAlpha > 0.005) {
                                ctx.beginPath()
                                for (var i = 0; i < feats.length; i++) {
                                    if (feats[i].id !== selId) addPath(ctx, feats[i])
                                }
                                ctx.strokeStyle = css(cBorder, 0.22 * otherAlpha)
                                ctx.lineWidth = 0.8
                                ctx.stroke()
                            }

                            // Paso 2: fill hover (solo si no es el seleccionado)
                            if (hovId && hovId !== selId && otherAlpha > 0.005) {
                                for (var j = 0; j < feats.length; j++) {
                                    if (feats[j].id !== hovId) continue
                                    ctx.beginPath()
                                    addPath(ctx, feats[j])
                                    ctx.fillStyle = css(cHover, 0.12 * otherAlpha)
                                    ctx.fill()
                                    break
                                }
                            }

                            // Paso 3: fill + borde del seleccionado (siempre visible)
                            if (selId) {
                                for (var k = 0; k < feats.length; k++) {
                                    if (feats[k].id !== selId) continue
                                    ctx.beginPath()
                                    addPath(ctx, feats[k])
                                    ctx.fillStyle = css(cFill, 0.35)
                                    ctx.fill()
                                    ctx.strokeStyle = css(cFill, 0.85)
                                    ctx.lineWidth = 1.8
                                    ctx.stroke()
                                    break
                                }
                            }
                        }
                    }

                    Text {
                        visible: mapBox.coords === null
                        anchors.centerIn: parent
                        text: I18n.t("config.datetime.no_coords")
                        color: Theme.muted
                        font { pixelSize: 11; family: Theme.fontFamily }
                    }

                    // MouseArea: zoom + pan + hover + click por polígono
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: isDragging ? Qt.ClosedHandCursor : Qt.CrossCursor

                        property point pressPos: Qt.point(0, 0)
                        property bool isDragging: false

                        // Timer para debounce del hover (evita raycast en cada pixel)
                        Timer {
                            id: hoverTimer
                            interval: 25; repeat: false
                            property real hx: 0; property real hy: 0
                            onTriggered: {
                                if (tzCanvas.tzFeatures.length > 0)
                                    tzCanvas.hoveredTz = tzCanvas.tzAt(hx, hy)
                            }
                        }

                        onPressed: function(mouse) {
                            pressPos = Qt.point(mouse.x, mouse.y)
                            isDragging = false
                        }
                        onPositionChanged: function(mouse) {
                            if (pressed) {
                                var dx = mouse.x - pressPos.x
                                var dy = mouse.y - pressPos.y
                                if (!isDragging && (Math.abs(dx) > 4 || Math.abs(dy) > 4))
                                    isDragging = true
                                if (isDragging) {
                                    mapBox.mapOffX += mouse.x - pressPos.x
                                    mapBox.mapOffY += mouse.y - pressPos.y
                                    pressPos = Qt.point(mouse.x, mouse.y)
                                    mapBox.clampOffset()
                                }
                            } else {
                                hoverTimer.hx = mouse.x
                                hoverTimer.hy = mouse.y
                                hoverTimer.restart()
                            }
                        }
                        onExited: { tzCanvas.hoveredTz = ""; hoverTimer.stop() }
                        onReleased: function(mouse) {
                            var wasDragging = isDragging
                            isDragging = false
                            if (wasDragging) return
                            // Click: polígono primero, fallback a nearestTz
                            var tz = tzCanvas.tzAt(mouse.x, mouse.y)
                            if (!tz) {
                                if (worldMap.paintedWidth <= 0) return
                                var relX = mouse.x - mapTransform.imgX
                                var relY = mouse.y - mapTransform.imgY
                                if (relX < 0 || relX > worldMap.paintedWidth
                                 || relY < 0 || relY > worldMap.paintedHeight) return
                                var lng = (relX / worldMap.paintedWidth) * 360 - 180
                                var lat = 90 - (relY / worldMap.paintedHeight) * 180
                                tz = root.nearestTz(lat, lng)
                            }
                            if (!tz) return
                            root.pendingTz = tz
                            var slash = tz.indexOf("/")
                            root.pendingRegion = slash > 0 ? tz.substring(0, slash) : tz
                        }
                        onWheel: function(wheel) {
                            var factor = wheel.angleDelta.y > 0 ? 1.18 : (1.0 / 1.18)
                            var newZoom = Math.max(mapBox.minZoom, Math.min(mapBox.maxZoom, mapBox.mapZoom * factor))
                            if (newZoom !== mapBox.mapZoom) {
                                mapBox.mapOffX = wheel.x - (wheel.x - mapBox.mapOffX) * (newZoom / mapBox.mapZoom)
                                mapBox.mapOffY = wheel.y - (wheel.y - mapBox.mapOffY) * (newZoom / mapBox.mapZoom)
                                mapBox.mapZoom = newZoom
                                mapBox.clampOffset()
                            }
                            wheel.accepted = true
                        }
                    }
                }

                // ── Selectores ────────────────────────────────────
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    // Región
                    ColumnLayout {
                        Layout.preferredWidth: 220
                        spacing: 4

                        Text {
                            text: I18n.t("config.datetime.region")
                            color: Theme.muted
                            font { pixelSize: 10; bold: true; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 1.0 }
                        }

                        Dropdown {
                            id: regionDrop
                            Layout.fillWidth: true
                            model: DateTimeState.regionKeys
                            currentValue: root.pendingRegion
                            displayFor: function(k) { return DateTimeState.regionLabel(k) }
                            onItemSelected: function(k) {
                                root.pendingRegion = k
                                var list = DateTimeState.regionMap[k]
                                if (list && list.length > 0)
                                    root.pendingTz = k + "/" + list[0]
                            }
                        }
                    }

                    // Ciudad
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: I18n.t("config.datetime.timezone")
                            color: Theme.muted
                            font { pixelSize: 10; bold: true; family: Theme.fontFamily; capitalization: Font.AllUppercase; letterSpacing: 1.0 }
                        }

                        Dropdown {
                            id: cityDrop
                            Layout.fillWidth: true
                            model: DateTimeState.regionMap[root.pendingRegion] || []
                            currentValue: {
                                var s = root.pendingTz.indexOf("/")
                                return s > 0 ? root.pendingTz.substring(s + 1) : ""
                            }
                            displayFor: function(c) { return c.replace(/_/g, " ").replace(/\//g, ", ") }
                            onItemSelected: function(c) {
                                root.pendingTz = root.pendingRegion + "/" + c
                            }
                        }
                    }
                }

                Item { Layout.fillHeight: true }
            }
        }

        // ── Footer ────────────────────────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            Layout.bottomMargin: 4

            Text {
                visible: DateTimeState.applyInFlight
                text: I18n.t("common.actions.applying")
                color: Theme.muted
                font { pixelSize: 11; family: Theme.fontFamily }
                Layout.alignment: Qt.AlignVCenter
            }

            Item { Layout.fillWidth: true }

            // Cancelar
            Rectangle {
                id: cancelBtn
                visible: root.hasChanges && !DateTimeState.applyInFlight
                implicitWidth: cancelTxt.implicitWidth + 28
                implicitHeight: 34
                radius: 8
                color: cancelMA.pressed
                    ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.18)
                    : cancelHov.containsMouse
                        ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                        : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                border.width: 1
                Behavior on color {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 80 } }
                HoverHandler { id: cancelHov }
                Text {
                    id: cancelTxt
                    anchors.centerIn: parent
                    text: I18n.t("common.actions.cancel")
                    color: Theme.text
                    font { pixelSize: 13; family: Theme.fontFamily }
                }
                MouseArea {
                    id: cancelMA
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.resetPending()
                }
            }

            // Aplicar
            Rectangle {
                id: applyBtn
                readonly property bool enabledNow: root.hasChanges && !DateTimeState.applyInFlight
                implicitWidth: applyTxt.implicitWidth + 32
                implicitHeight: 34
                Layout.leftMargin: 8
                radius: 8
                opacity: enabledNow ? 1.0 : 0.5
                color: applyMA.pressed
                    ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.18), 0.65)
                    : applyHov.containsMouse && enabledNow
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42)
                        : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                scale: applyMA.pressed ? 0.94 : 1.0
                Behavior on color {
                    enabled: !GamemodeService.gamemodeActive
                     ColorAnimation { duration: 80 } }
                Behavior on scale {
                    enabled: !GamemodeService.gamemodeActive
                     NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                HoverHandler { id: applyHov }
                Text {
                    id: applyTxt
                    anchors.centerIn: parent
                    text: I18n.t("common.actions.apply")
                    color: Theme.accent
                    font { pixelSize: 13; bold: true; family: Theme.fontFamily }
                }
                MouseArea {
                    id: applyMA
                    anchors.fill: parent
                    enabled: applyBtn.enabledNow
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.applyPending()
                }
            }
        }
    }

    // ───────────────────────────────────────────────────────────────────
    // Componentes auxiliares
    // ───────────────────────────────────────────────────────────────────
    component TabPill: Rectangle {
        id: tab
        property string label: ""
        property bool active: false
        signal clicked()

        implicitHeight: 36
        radius: 10
        color: active
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.32)
            : tabMA.containsMouse
                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.04)
        border.color: active
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
            : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
        border.width: 1
        Behavior on color {
            enabled: !GamemodeService.gamemodeActive
             ColorAnimation { duration: 100 } }

        Text {
            anchors.centerIn: parent
            text: tab.label
            color: tab.active ? Theme.text : Theme.muted
            font { pixelSize: 12; family: Theme.fontFamily; bold: tab.active }
        }
        MouseArea {
            id: tabMA
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tab.clicked()
        }
    }

    component StepBtn: Rectangle {
        id: stp
        property string label: ""
        signal clicked()

        implicitWidth: 30
        implicitHeight: 30
        radius: 8
        color: stpMA.pressed
            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
            : stpHov.containsMouse
                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
        border.width: 1
        HoverHandler { id: stpHov }
        Behavior on color {
            enabled: !GamemodeService.gamemodeActive
             ColorAnimation { duration: 80 } }

        Timer {
            id: holdDelayTimer
            interval: 400; repeat: false
            onTriggered: holdRepeatTimer.start()
        }
        Timer {
            id: holdRepeatTimer
            interval: 80; repeat: true
            onTriggered: stp.clicked()
        }

        Text {
            anchors.centerIn: parent
            text: stp.label
            color: Theme.text
            font { pixelSize: 16; bold: true; family: Theme.fontFamily }
        }
        MouseArea {
            id: stpMA
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onPressed: { stp.clicked(); holdDelayTimer.restart() }
            onReleased: { holdDelayTimer.stop(); holdRepeatTimer.stop() }
            onCanceled: { holdDelayTimer.stop(); holdRepeatTimer.stop() }
        }
    }

    // Dropdown con Popup — renderiza en la capa overlay de la ventana,
    // escapa clip de ancestros y queda siempre por encima de todo.
    component Dropdown: Item {
        id: dd
        property var model: []
        property string currentValue: ""
        property var displayFor: function(v) { return v }
        signal itemSelected(string v)

        implicitHeight: 32
        clip: false

        // Trigger
        Rectangle {
            width: parent.width
            height: 32
            radius: 8
            color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 1)
            border.color: listPopup.visible
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
            border.width: 1
            Behavior on border.color {
                enabled: !GamemodeService.gamemodeActive
                 ColorAnimation { duration: 120 } }

            RowLayout {
                anchors { fill: parent; leftMargin: 10; rightMargin: 8 }
                spacing: 6
                Text {
                    Layout.fillWidth: true
                    text: dd.currentValue ? dd.displayFor(dd.currentValue) : "—"
                    color: Theme.text
                    font { pixelSize: 12; family: Theme.fontFamily }
                    elide: Text.ElideRight
                }
                Image {
                    width: 12; height: 12
                    source: Theme.iconsPath + "chevron-down.svg"
                    sourceSize: Qt.size(12, 12)
                    rotation: listPopup.visible ? 0 : 180
                    Behavior on rotation {
                        enabled: !GamemodeService.gamemodeActive
                         NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                    layer.enabled: true
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: Theme.muted }
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: listPopup.visible ? listPopup.close() : listPopup.open()
            }
        }

        // Popup renderiza en overlay → escapa clip de ConfigApp, z garantizado.
        Popup {
            id: listPopup
            y: -height - 4
            width: dd.width
            padding: 4
            closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

            enter: Transition {
    enabled: !GamemodeService.gamemodeActive
     NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 140; easing.type: Easing.OutCubic } }
            exit:  Transition {
    enabled: !GamemodeService.gamemodeActive
     NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 110 } }

            background: Rectangle {
                radius: 8
                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 1)
                border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                border.width: 1
            }

            contentItem: Flickable {
                implicitHeight: Math.min(listCol.implicitHeight, 212)
                contentHeight: listCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                    visible: size < 1.0
                    contentItem: Rectangle {
                        implicitWidth: 3; radius: 1.5
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                    }
                }
                ColumnLayout {
                    id: listCol
                    width: parent.width
                    spacing: 1
                    Repeater {
                        model: dd.model
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool active: modelData === dd.currentValue
                            Layout.fillWidth: true
                            implicitHeight: 28
                            radius: 6
                            color: active
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
                                : itemHov.containsMouse
                                    ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.10)
                                    : Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 1)
                            Behavior on color {
                                enabled: !GamemodeService.gamemodeActive
                                 ColorAnimation { duration: 80 } }
                            HoverHandler { id: itemHov }
                            Text {
                                anchors { verticalCenter: parent.verticalCenter; left: parent.left; leftMargin: 8; right: parent.right; rightMargin: 8 }
                                text: dd.displayFor(modelData)
                                color: active ? Theme.accent : Theme.text
                                font { pixelSize: 11; bold: active; family: Theme.fontFamily }
                                elide: Text.ElideRight
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    dd.itemSelected(modelData)
                                    listPopup.close()
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
