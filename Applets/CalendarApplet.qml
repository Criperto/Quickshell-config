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

    LazyLoader {
        active: AppletManager.current === "calendar" || AppletManager.previous === "calendar"

        PanelWindow {
            id: calendarWindow

            screen: AppletManager.anchorScreen ?? Quickshell.screens[0]

            WlrLayershell.namespace: "calendar_applet"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            anchors.top:    true
            anchors.bottom: true
            anchors.left:   true
            anchors.right:  true
            exclusiveZone: 0

            color: "transparent"

            readonly property real _sideMargin: 8
            function clampX(rawX, w) {
                return Math.max(_sideMargin,
                       Math.min(width - w - _sideMargin, rawX))
            }

            readonly property real effectiveAnchorX:
                AppletManager.current === "calendar"
                    ? AppletManager.anchorX
                    : AppletManager.prevAnchorX

            // ── Safety timer: evita cierre inmediato al abrir ──────────────────────────
            Timer {
                id: _proximityGuard
                interval: 300
                running: false
                repeat: false
            }
            // Reiniciar el guard cada vez que el applet se abre
            Connections {
                target: AppletManager
                function onCurrentChanged() {
                    if (AppletManager.current === "calendar") _proximityGuard.restart()
                }
            }

            // ── Dismiss por proximidad ─────────────────────────────────────────────────
            MouseArea {
                anchors.fill: parent
                z: 0
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                // Margen = 10% de la dimensión menor de la pantalla, mínimo 80px
                readonly property real _marg: Math.max(80, Math.min(parent.width, parent.height) * 0.10)

                function _checkProx(mx, my) {
                    if (_proximityGuard.running) return
                    if (morphBg.width <= 0 || morphBg.height <= 0) return

                    var minX = morphBg.x - _marg
                    var maxX = morphBg.x + morphBg.width  + _marg
                    var minY = morphBg.y - _marg
                    var maxY = morphBg.y + morphBg.height + _marg

                    // Corredor seguro hacia el MainPanel (barra superior o inferior)
                    if (AppletManager.barAtBottom) maxY = parent.height
                    else                           minY = 0

                    var inZone = mx >= minX && mx <= maxX && my >= minY && my <= maxY
                    if (!inZone) AppletManager.close()
                }

                onPositionChanged: (mouse) => _checkProx(mouse.x, mouse.y)
                onClicked: AppletManager.close()
            }

            // ── Estado ────────────────────────────────────────────────────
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
                onTriggered: calendarWindow.today = new Date()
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
                    to:       -calendarWindow.slideDir * calendarWindow.innerWidth
                    duration: 120
                    easing.type: Easing.InCubic
                }
                ScriptAction {
                    script: {
                        calendarWindow.displayMonth = calendarWindow.pendingMonth
                        calendarWindow.displayYear  = calendarWindow.pendingYear
                        slideContent.x = calendarWindow.slideDir * calendarWindow.innerWidth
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

            // ── Fondo morfable ────────────────────────────────────────────
            ClippingRectangle {
                id: morphBg

                anchors.top:          AppletManager.barAtBottom ? undefined : parent.top
                anchors.bottom:       AppletManager.barAtBottom ? parent.bottom : undefined
                anchors.topMargin:    AppletManager.barAtBottom ? 0 : (calendarWindow.margins.top + AppletManager.barTopOffset + 5)
                anchors.bottomMargin: AppletManager.barAtBottom ? (calendarWindow.margins.bottom + AppletManager.barBottomOffset + 5) : 0

                property bool skipAnim: true

                readonly property real targetX: {
                    var w = calendarWindow.cardW
                    var screenW = AppletManager.anchorScreen
                                  ? AppletManager.anchorScreen.width : 1920
                    return AppletManager.calcX(calendarWindow.effectiveAnchorX, w, screenW, calendarWindow._sideMargin)
                }

                x:      targetX
                width:  calendarWindow.cardW
                height: calendarContent.implicitHeight

                Behavior on x      { enabled: !morphBg.skipAnim; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on width  { enabled: !morphBg.skipAnim; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                Behavior on height { enabled: !morphBg.skipAnim; NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }

                radius: 20
                color: BarStyleConfig.appletBgColor

                Component.onCompleted: {
                    var hasPrev = AppletManager.prevAnchorX > 0
                                && AppletManager.prevAnchorScreen === AppletManager.anchorScreen
                    if (hasPrev) {
                        width  = AppletManager.prevCardWidth
                        height = AppletManager.prevCardHeight
                        var screenW = AppletManager.anchorScreen ? AppletManager.anchorScreen.width : 1920
                        x = AppletManager.calcX(AppletManager.prevAnchorX, width, screenW, calendarWindow._sideMargin)
                        skipAnim = false
                        width  = Qt.binding(function() { return calendarWindow.cardW })
                        height = Qt.binding(function() { return calendarContent.implicitHeight })
                        x      = Qt.binding(function() { return morphBg.targetX })
                    } else {
                        skipAnim = false
                    }
                }

                // ── Contenido ─────────────────────────────────────────────
                Rectangle {
                    id: calendarContent

                    width:         calendarWindow.cardW
                    implicitWidth: calendarWindow.cardW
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
                            if (delta > 0)      calendarWindow.goNext()
                            else if (delta < 0) calendarWindow.goPrev()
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
                                text: calendarWindow.today.getDate() + "/" + (calendarWindow.today.getMonth() + 1)
                                color: Theme.color15
                                font { family: Theme.fontFamilyDisplay; pixelSize: 64; weight: Font.Bold }
                                Layout.alignment: Qt.AlignVCenter
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: calendarWindow.copyText(
                                        calendarWindow.today.getDate() + "/" +
                                        (calendarWindow.today.getMonth() + 1) + "/" +
                                        calendarWindow.today.getFullYear(),
                                        I18n.t("common.calendar.date_copied", "Fecha copiada"))
                                }
                            }

                            Item { Layout.fillWidth: true }

                            RowLayout {
                                spacing: 0
                                Layout.alignment: Qt.AlignVCenter

                                Text {
                                    text: calendarWindow.clockHHMM
                                    color: Theme.color15
                                    font { family: Theme.fontFamily; pixelSize: 40; bold: true }
                                    Layout.alignment: Qt.AlignVCenter
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: calendarWindow.copyText(calendarWindow.clockHHMM, I18n.t("common.calendar.time_copied", "Hora copiada"))
                                    }
                                }
                                Text {
                                    text: ":" + calendarWindow.clockSS
                                    color: Theme.muted
                                    font { family: Theme.fontFamily; pixelSize: 22 }
                                    Layout.alignment: Qt.AlignVCenter
                                    bottomPadding: 5
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: calendarWindow.copyText(calendarWindow.clockHHMM + ":" + calendarWindow.clockSS, I18n.t("common.calendar.time_copied", "Hora copiada"))
                                    }
                                }
                            }
                        }

                        // ── "HOY:" label ──────────────────────────────────
                        Text {
                            text: I18n.t("common.calendar.today", "HOY") + ":  " + calendarWindow.todayFullLabel
                            color: Theme.muted
                            font { family: Theme.fontFamily; pixelSize: 12; bold: true }
                            Layout.bottomMargin: 14
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: calendarWindow.copyText(calendarWindow.todayFullLabel, I18n.t("common.calendar.date_copied", "Fecha copiada"))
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
                                    onClicked: calendarWindow.goPrev()
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                text: calendarWindow.monthNames[calendarWindow.displayMonth]
                                      + "  " + calendarWindow.displayYear
                                color: Theme.color15
                                font { family: Theme.fontFamily; pixelSize: 14; bold: true }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: calendarWindow.goToday()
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
                                    onClicked: calendarWindow.goNext()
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
                                        model: calendarWindow.dayNames
                                        Text {
                                            width: calendarWindow.innerWidth / 7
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

                                    property int offset:   calendarWindow.firstWeekday(calendarWindow.displayYear, calendarWindow.displayMonth)
                                    property int numDays:  calendarWindow.daysInMonth(calendarWindow.displayYear, calendarWindow.displayMonth)
                                    property int prevDays: calendarWindow.daysInPrevMonth(calendarWindow.displayYear, calendarWindow.displayMonth)

                                    Repeater {
                                        model: 42

                                        Item {
                                            width:  calendarWindow.innerWidth / 7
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
                                                && dayNum === calendarWindow.today.getDate()
                                                && calendarWindow.displayMonth === calendarWindow.today.getMonth()
                                                && calendarWindow.displayYear  === calendarWindow.today.getFullYear()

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

                                property real cellW: calendarWindow.innerWidth / 7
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
                                    var dm    = calendarWindow.displayMonth
                                    var dy    = calendarWindow.displayYear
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
                        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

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

            } // morphBg

        }
    }
}
