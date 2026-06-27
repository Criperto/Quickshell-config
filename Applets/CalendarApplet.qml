import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Wayland
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Layouts
import ".."

Scope {
    id: root

    AppletPopup {
        id: popup
        appletName: "calendar"

        contentComponent: Component {
            Item {
                id: calendarCardContainer
                width: calendarContent.width
                height: calendarContent.height

                property var  today:        new Date()
                property int  displayYear:  today.getFullYear()
                property int  displayMonth: today.getMonth()

                property int pendingMonth: 0
                property int pendingYear:  0
                property int slideDir:     1

                property string clockHHMM: Qt.formatTime(today, "HH:mm")
                property string clockSS:   Qt.formatTime(today, "ss")
                property string todayFullLabel: {
                    var days   = I18n.tArr("common.calendar.days_long")
                    var months = I18n.tArr("common.calendar.months_long")
                    var of     = I18n.t("common.calendar.of", "de")
                    var dayStr   = days[today.getDay()]     || today.toLocaleDateString(Qt.locale(), "dddd")
                    var monthStr = months[today.getMonth()] || today.toLocaleDateString(Qt.locale(), "MMMM")
                    return dayStr + " " + today.getDate() + " " + of + " " + monthStr
                }

                Timer {
                    interval: 1000
                    running: AppletManager.current === "calendar"
                    repeat: true
                    onTriggered: calendarCardContainer.today = new Date()
                }

                property var monthNames: {
                    var arr = I18n.tArr("common.calendar.months_title")
                    return arr.length > 0 ? arr : [
                        "Enero","Febrero","Marzo","Abril","Mayo","Junio",
                        "Julio","Agosto","Septiembre","Octubre","Noviembre","Diciembre"
                    ]
                }
                property var dayNames: {
                    var arr = I18n.tArr("common.calendar.days_short_mon_first")
                    return arr.length > 0 ? arr : ["LU","MA","MI","JU","VI","SA","DO"]
                }

                readonly property int cardW: 340
                property int innerWidth: cardW - 32

                function firstWeekday(year, month) {
                    var d = new Date(year, month, 1).getDay()
                    return (d + 6) % 7
                }
                function daysInMonth(year, month) {
                    return new Date(year, month + 1, 0).getDate()
                }
                function daysInPrevMonth(year, month) {
                    return new Date(year, month, 0).getDate()
                }

                // ── Navegación ────────────────────────────────────────────────
                function resetTooltip() {
                    cellTipTimer.stop()
                    calendarContent._tipVisible = false
                    gridHoverArea.lastRow = -1
                    gridHoverArea.lastCol = -1
                }
                function goNext() {
                    if (slideOutAnim.running) return
                    resetTooltip()
                    slideDir     = 1
                    pendingYear  = (displayMonth === 11) ? displayYear + 1 : displayYear
                    pendingMonth = (displayMonth === 11) ? 0 : displayMonth + 1
                    slideOutAnim.start()
                }
                function goPrev() {
                    if (slideOutAnim.running) return
                    resetTooltip()
                    slideDir     = -1
                    pendingYear  = (displayMonth === 0) ? displayYear - 1 : displayYear
                    pendingMonth = (displayMonth === 0) ? 11 : displayMonth - 1
                    slideOutAnim.start()
                }
                function goToday() {
                    if (slideOutAnim.running) return
                    resetTooltip()
                    var t = new Date()
                    var nm = t.getMonth(), ny = t.getFullYear()
                    if (nm === displayMonth && ny === displayYear) return
                    today        = t
                    slideDir     = (ny > displayYear || (ny === displayYear && nm > displayMonth)) ? 1 : -1
                    pendingMonth = nm
                    pendingYear  = ny
                    slideOutAnim.start()
                }

                // ── Clipboard + notify ────────────────────────────────────────
                Process {
                    id: wlCopyProc
                    running: false
                    onExited: running = false
                }
                Process {
                    id: notifyProc
                    running: false
                    onExited: running = false
                }
                function copyText(t, summary) {
                    var startCopy = function() {
                        wlCopyProc.command = ["wl-copy", "--", t]
                        wlCopyProc.running = true
                    }
                    if (wlCopyProc.running) {
                        wlCopyProc.running = false
                        Qt.callLater(startCopy)
                    } else {
                        startCopy()
                    }

                    var startNotify = function() {
                        notifyProc.command = ["notify-send", "-u", "low", "-a", I18n.t("common.system", "Sistema"), summary || I18n.t("common.actions.copied", "Copiado"), t]
                        notifyProc.running = true
                    }
                    if (notifyProc.running) {
                        notifyProc.running = false
                        Qt.callLater(startNotify)
                    } else {
                        startNotify()
                    }
                }

                // ── Animación de slide ────────────────────────────────────────
                SequentialAnimation {
                    id: slideOutAnim

                    NumberAnimation {
                        target:   slideContent
                        property: "x"
                        to:       -calendarCardContainer.slideDir * calendarCardContainer.innerWidth
                        duration: 120
                        easing.type: Easing.InCubic
                    }
                    ScriptAction {
                        script: {
                            calendarCardContainer.displayMonth = calendarCardContainer.pendingMonth
                            calendarCardContainer.displayYear  = calendarCardContainer.pendingYear
                            slideContent.x = calendarCardContainer.slideDir * calendarCardContainer.innerWidth
                        }
                    }
                    NumberAnimation {
                        target:   slideContent
                        property: "x"
                        to:       0
                        duration: 120
                        easing.type: Easing.OutCubic
                    }
                }

                Rectangle {
                    id: calendarContent


                    width:         calendarCardContainer.cardW
                    implicitWidth: calendarCardContainer.cardW
                    implicitHeight: contentColumn.implicitHeight + 32
                    radius: 20
                    color:  "transparent"

                    Component.onCompleted: {
                        AppletManager.cardWidth  = implicitWidth
                        AppletManager.cardHeight = implicitHeight
                    }
                    onImplicitWidthChanged:  AppletManager.cardWidth  = implicitWidth
                    onImplicitHeightChanged: AppletManager.cardHeight = implicitHeight

                    property bool   _tipVisible: false
                    property real   _tipX:       0
                    property real   _tipY:       0
                    property string _tipText:    ""

                    Timer {
                        id: cellTipTimer
                        interval: 500
                        repeat: false
                        onTriggered: calendarContent._tipVisible = true
                    }

                    MouseArea {
                        anchors.fill: parent
                        z: 0
                        onClicked: {}
                        onWheel: (wheel) => {
                            var dx = wheel.angleDelta.x
                            var dy = wheel.angleDelta.y
                            var delta = Math.abs(dx) >= Math.abs(dy) ? -dx : dy
                            if (delta > 0)      calendarCardContainer.goNext()
                            else if (delta < 0) calendarCardContainer.goPrev()
                        }
                    }

                    ColumnLayout {
                        id: contentColumn
                        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
                        spacing: 0

                        // ── Fecha + Reloj ─────────────────────────────────
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.bottomMargin: 2
                            spacing: 0

                            Text {
                                text: calendarCardContainer.today.getDate() + "/" + (calendarCardContainer.today.getMonth() + 1)
                                color: Theme.color15
                                font { family: Theme.fontFamilyDisplay; pixelSize: 64; weight: Font.Bold }
                                Layout.alignment: Qt.AlignVCenter
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: calendarCardContainer.copyText(
                                        calendarCardContainer.today.getDate() + "/" +
                                        (calendarCardContainer.today.getMonth() + 1) + "/" +
                                        calendarCardContainer.today.getFullYear(),
                                        I18n.t("common.calendar.date_copied", "Fecha copiada"))
                                }
                            }

                            Item { Layout.fillWidth: true }

                            RowLayout {
                                spacing: 0
                                Layout.alignment: Qt.AlignVCenter

                                Text {
                                    text: calendarCardContainer.clockHHMM
                                    color: Theme.color15
                                    font { family: Theme.fontFamily; pixelSize: 40; bold: true }
                                    Layout.alignment: Qt.AlignVCenter
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: calendarCardContainer.copyText(calendarCardContainer.clockHHMM, I18n.t("common.calendar.time_copied", "Hora copiada"))
                                    }
                                }
                                Text {
                                    text: ":" + calendarCardContainer.clockSS
                                    color: Theme.muted
                                    font { family: Theme.fontFamily; pixelSize: 22 }
                                    Layout.alignment: Qt.AlignVCenter
                                    bottomPadding: 5
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: calendarCardContainer.copyText(calendarCardContainer.clockHHMM + ":" + calendarCardContainer.clockSS, I18n.t("common.calendar.time_copied", "Hora copiada"))
                                    }
                                }
                            }
                        }

                        // ── "HOY:" label ──────────────────────────────────
                        Text {
                            text: I18n.t("common.calendar.today", "HOY") + ":  " + calendarCardContainer.todayFullLabel
                            color: Theme.muted
                            font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                            Layout.bottomMargin: 14
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: calendarCardContainer.copyText(calendarCardContainer.todayFullLabel, I18n.t("common.calendar.date_copied", "Fecha copiada"))
                            }
                        }

                        // ── Separador ─────────────────────────────────────
                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 1
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.1)
                            Layout.bottomMargin: 12
                        }

                        // ── Cabecera del mes ──────────────────────────────
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.bottomMargin: 8

                            Item {
                                width: 20; height: 20
                                Image {
                                    id: chevronLeft
                                    anchors.fill: parent
                                    source: Theme.iconsPath + "chevron-left.svg"
                                    sourceSize: Qt.size(20, 20)
                                    visible: false
                                }
                                ColorOverlay {
                                    anchors.fill: parent
                                    source: chevronLeft
                                    color: Theme.color2
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: calendarCardContainer.goPrev()
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: calendarCardContainer.monthNames[calendarCardContainer.displayMonth]
                                      + "  " + calendarCardContainer.displayYear
                                color: Theme.color15
                                font { family: Theme.fontFamily; pixelSize: 14; bold: true }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: calendarCardContainer.goToday()
                                }
                            }

                            Item {
                                width: 20; height: 20
                                Image {
                                    id: chevronRight
                                    anchors.fill: parent
                                    source: Theme.iconsPath + "chevron-right.svg"
                                    sourceSize: Qt.size(20, 20)
                                    visible: false
                                }
                                ColorOverlay {
                                    anchors.fill: parent
                                    source: chevronRight
                                    color: Theme.color2
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: calendarCardContainer.goNext()
                                }
                            }
                        }

                        // ── Área clipeada con slide ───────────────────────
                        Item {
                            id: slideAreaItem
                            Layout.fillWidth: true
                            implicitHeight: slideContent.implicitHeight
                            clip: true

                            Column {
                                id: slideContent
                                width: parent.width
                                spacing: 4

                                // Nombres de días
                                Row {
                                    spacing: 0
                                    Repeater {
                                        model: calendarCardContainer.dayNames
                                        Text {
                                            width: calendarCardContainer.innerWidth / 7
                                            horizontalAlignment: Text.AlignHCenter
                                            text: modelData
                                            color: Theme.color3
                                            font { family: Theme.fontFamily; pixelSize: 11; bold: true }
                                        }
                                    }
                                }

                                // Grid de 42 celdas (prev/actual/next month overflow)
                                Grid {
                                    id: dayGrid
                                    columns: 7
                                    spacing: 0

                                    property int offset:   calendarCardContainer.firstWeekday(calendarCardContainer.displayYear, calendarCardContainer.displayMonth)
                                    property int numDays:  calendarCardContainer.daysInMonth(calendarCardContainer.displayYear, calendarCardContainer.displayMonth)
                                    property int prevDays: calendarCardContainer.daysInPrevMonth(calendarCardContainer.displayYear, calendarCardContainer.displayMonth)

                                    Repeater {
                                        model: 42

                                        Item {
                                            width:  calendarCardContainer.innerWidth / 7
                                            height: 34

                                            property bool isPrev: index < dayGrid.offset
                                            property bool isNext: index >= dayGrid.offset + dayGrid.numDays
                                            property bool isCurrent: !isPrev && !isNext

                                            property int dayNum: {
                                                if (isPrev) return dayGrid.prevDays - dayGrid.offset + 1 + index
                                                if (isNext) return index - dayGrid.offset - dayGrid.numDays + 1
                                                return index - dayGrid.offset + 1
                                            }

                                            property bool isToday: isCurrent
                                                && dayNum === calendarCardContainer.today.getDate()
                                                && calendarCardContainer.displayMonth === calendarCardContainer.today.getMonth()
                                                && calendarCardContainer.displayYear  === calendarCardContainer.today.getFullYear()

                                            Rectangle {
                                                anchors.centerIn: parent
                                                width: 28; height: 28
                                                radius: 8
                                                visible: isToday
                                                color: Theme.accent
                                            }

                                            Text {
                                                anchors.centerIn: parent
                                                text: dayNum
                                                color: isToday   ? Theme.color0
                                                     : isCurrent ? Theme.color15
                                                     : Theme.muted
                                                font { family: Theme.fontFamily; pixelSize: 13; bold: isToday }
                                            }
                                        }
                                    }
                                }
                            }

                            // Hover tracker sobre el grid — un solo MouseArea, sin mapToItem desde delegates
                            MouseArea {
                                id: gridHoverArea
                                x: 0
                                y: slideContent.y + dayGrid.y
                                width: parent.width
                                height: 6 * 34
                                hoverEnabled: true
                                z: 2
                                onWheel: (wheel) => { wheel.accepted = false }

                                property real cellW: calendarCardContainer.innerWidth / 7
                                property int hovRow: containsMouse ? Math.floor(mouseY / 34) : -1
                                property int hovCol: containsMouse ? Math.floor(mouseX / cellW) : -1
                                property int lastRow: -1
                                property int lastCol: -1

                                onEntered:  { lastRow = -1; lastCol = -1; updateCell() }
                                onExited:   { cellTipTimer.stop(); calendarContent._tipVisible = false }
                                onPositionChanged: updateCell()

                                function updateCell() {
                                    if (hovRow < 0 || hovRow > 5 || hovCol < 0 || hovCol > 6) return
                                    if (hovRow === lastRow && hovCol === lastCol) return
                                    lastRow = hovRow
                                    lastCol = hovCol
                                    calendarContent._tipVisible = false
                                    cellTipTimer.stop()

                                    var idx   = hovRow * 7 + hovCol
                                    var off   = dayGrid.offset
                                    var nDays = dayGrid.numDays
                                    var pDays = dayGrid.prevDays
                                    var dm    = calendarCardContainer.displayMonth
                                    var dy    = calendarCardContainer.displayYear
                                    var dayNum, m, y
                                    if (idx < off) {
                                        dayNum = pDays - off + 1 + idx
                                        m = dm === 0 ? 11 : dm - 1
                                        y = dm === 0 ? dy - 1 : dy
                                    } else if (idx >= off + nDays) {
                                        dayNum = idx - off - nDays + 1
                                        m = dm === 11 ? 0 : dm + 1
                                        y = dm === 11 ? dy + 1 : dy
                                    } else {
                                        dayNum = idx - off + 1; m = dm; y = dy
                                    }
                                    var dn = I18n.tArr("common.calendar.days_long")
                                    var mn = I18n.tArr("common.calendar.months_long")
                                    var of = I18n.t("common.calendar.of", "de")
                                    var d  = new Date(y, m, dayNum)
                                    var dayStr   = dn[d.getDay()] || d.toLocaleDateString(Qt.locale(), "dddd")
                                    var monthStr = mn[m]          || d.toLocaleDateString(Qt.locale(), "MMMM")
                                    calendarContent._tipText = dayStr + " " + dayNum + " " + of + " " + monthStr

                                    var pt = gridHoverArea.mapToItem(calendarContent,
                                        (hovCol + 0.5) * cellW, hovRow * 34)
                                    calendarContent._tipX = pt.x
                                    calendarContent._tipY = pt.y
                                    cellTipTimer.start()
                                }
                            }
                        }
                    }

                    Rectangle {
                        id: dayTooltip
                        z: 10
                        visible: opacity > 0
                        opacity: calendarContent._tipVisible ? 1 : 0
                        Behavior on opacity {
                            enabled: !GamemodeService.gamemodeActive
                             NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

                        width:  tipLabel.implicitWidth + 16
                        height: tipLabel.implicitHeight + 8
                        radius: 8
                        color: Qt.hsva(
                            Theme.color0.hsvHue,
                            Math.min(1.0, Theme.color0.hsvSaturation),
                            Math.min(1.0, Theme.color0.hsvValue + 0.25),
                            0.95
                        )

                        x: Math.max(4, Math.min(calendarContent.width - width - 4,
                                                calendarContent._tipX - width / 2))
                        y: Math.max(4, calendarContent._tipY - height - 6)

                        Text {
                            id: tipLabel
                            anchors.centerIn: parent
                            text: calendarContent._tipText
                            color: Theme.color15
                            font { family: Theme.fontFamily; pixelSize: 12 }
                        }
                    }
                }
            }
        }
    }
}
