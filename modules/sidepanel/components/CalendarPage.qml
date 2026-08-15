// ─────────────────────────────────────────────────────────────────────────────
// CalendarPage.qml — Página de Reloj y Calendario para el SidePanel
// ─────────────────────────────────────────────────────────────────────────────

import "."
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import quickshell 1.0

Item {
    id: root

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
            return ["DO", "LU", "MA", "MI", "JU", "VI", "SA"];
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

        // ── RELOJ Y FECHA SUPERIOR (ESTILO MAQUETA) ─────────────────────────
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            // Reloj Gigante: 15:15:45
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

            // Fecha Completa: Martes 4 de agosto
            Text {
                text: root.todayFullLabel
                color: Theme.text

                font {
                    family: Theme.fontFamily
                    pixelSize: Theme.fontSizeDisplay
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.copyText(root.todayFullLabel, I18n.t("common.calendar.date_copied", "Fecha copiada"))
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
                                colorizationColor: Theme.accent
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
                                colorizationColor: Theme.accent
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
                                    color: Theme.accent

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

        Item {
            Layout.fillHeight: true
        }

    }

}
