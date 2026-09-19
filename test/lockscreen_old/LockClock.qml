// ─────────────────────────────────────────────────────────────────────────────
// LockClock.qml — Reloj animado tipo split-flap / reel y fecha internacionalizada
// ─────────────────────────────────────────────────────────────────────────────
import QtQuick
import QtQuick.Effects
import quickshell 1.0

Item {
    id: root

    property real scaleFactor: 1.0
    property var date: new Date()

    implicitWidth: clockRow.width
    implicitHeight: clockRow.height + dateRow.implicitHeight - Math.round(16 * root.scaleFactor)
    height: implicitHeight

    // Los 4 dígitos individuales del reloj
    readonly property string h1: {
        const h = date.getHours().toString().padStart(2, "0")
        return h[0]
    }
    readonly property string h2: {
        const h = date.getHours().toString().padStart(2, "0")
        return h[1]
    }
    readonly property string m1: {
        const m = date.getMinutes().toString().padStart(2, "0")
        return m[0]
    }
    readonly property string m2: {
        const m = date.getMinutes().toString().padStart(2, "0")
        return m[1]
    }

    Timer {
        id: clockTimer
        running: true
        repeat: true
        interval: 1000
        onTriggered: root.date = new Date()
    }

    // ── Helper: componente reutilizable para un solo dígito animado (Fold) ──
    component ClockDigit: Item {
        id: digitRoot
        property string digit: "0"
        property int staggerDelay: 0

        width: heightRef.implicitWidth
        height: heightRef.implicitHeight
        clip: true

        Text {
            id: heightRef
            text: "0"
            visible: false
            font.pointSize: Math.round(120 * root.scaleFactor)
            font.family: Theme.fontFamilyDisplay
            renderType: Text.NativeRendering
        }

        // ── Texto actual (visible en reposo) ──
        Text {
            id: currentText
            text: ""
            anchors.horizontalCenter: parent.horizontalCenter
            y: 0
            font.pointSize: Math.round(120 * root.scaleFactor)
            font.family: Theme.fontFamilyDisplay
            color: Theme.text
            renderType: Text.NativeRendering
            opacity: 1
            transform: Scale {
                id: currentScale
                yScale: 1
                origin.y: currentText.height
            }
        }

        // ── Texto entrante (arriba del actual, aplastado) ──
        Text {
            id: incomingText
            text: ""
            anchors.horizontalCenter: parent.horizontalCenter
            y: 0
            font.pointSize: Math.round(120 * root.scaleFactor)
            font.family: Theme.fontFamilyDisplay
            color: Theme.text
            renderType: Text.NativeRendering
            opacity: 0
            transform: Scale {
                id: incomingScale
                yScale: 0
                origin.y: 0
            }
        }

        Component.onCompleted: {
            currentText.text = digit
        }

        property string _prevDigit: digit

        onDigitChanged: {
            if (_prevDigit !== digit) {
                currentText.text = _prevDigit
                incomingText.text = digit
                if (Theme.animationsEnabled) {
                    slideAnim.start()
                } else {
                    currentText.text = digit
                }
                _prevDigit = digit
            }
        }

        // ── Animación de transición (fold) ──
        SequentialAnimation {
            id: slideAnim

            PauseAnimation { duration: digitRoot.staggerDelay }

            // Fase 2: aplastar el viejo
            ParallelAnimation {
                NumberAnimation {
                    target: currentScale
                    property: "yScale"
                    from: 1; to: 0
                    duration: 200
                    easing.type: Easing.InQuad
                }
                NumberAnimation {
                    target: currentText
                    property: "opacity"
                    from: 1; to: 0
                    duration: 160
                    easing.type: Easing.InQuad
                }
            }

            // Fase 3: desplegar el nuevo
            ParallelAnimation {
                NumberAnimation {
                    target: incomingScale
                    property: "yScale"
                    from: 0; to: 1
                    duration: 200
                    easing.type: Easing.OutBack
                    easing.overshoot: 1.2
                }
                NumberAnimation {
                    target: incomingText
                    property: "opacity"
                    from: 0; to: 1
                    duration: 160
                    easing.type: Easing.OutQuad
                }
            }

            // Reset
            ScriptAction {
                script: {
                    currentText.text = digitRoot.digit
                    currentText.opacity = 1
                    currentScale.yScale = 1
                    incomingText.opacity = 0
                    incomingScale.yScale = 0
                }
            }
        }
    }

    // ── Fila del reloj: H1 H2 : M1 M2 ──
    Row {
        id: clockRow
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        spacing: Math.round(-8 * root.scaleFactor)

        ClockDigit {
            digit: root.h1
            staggerDelay: 0
        }
        ClockDigit {
            digit: root.h2
            staggerDelay: 50
        }

        // ── Colon estático pulsante ──
        Text {
            id: colonText
            text: ":"
            font.pointSize: Math.round(120 * root.scaleFactor)
            font.family: Theme.fontFamilyDisplay
            color: Theme.text
            renderType: Text.NativeRendering

            SequentialAnimation on opacity {
                running: Theme.animationsEnabled
                loops: Animation.Infinite
                PauseAnimation { duration: 500 }
                NumberAnimation { from: 1; to: 0.4; duration: 150; easing.type: Easing.InOutQuad }
                NumberAnimation { from: 0.4; to: 1; duration: 350; easing.type: Easing.InOutQuad }
            }
        }

        ClockDigit {
            digit: root.m1
            staggerDelay: 100
        }
        ClockDigit {
            digit: root.m2
            staggerDelay: 150
        }
    }

    // ── FECHA + CLIMA ──
    readonly property string _dateStr: {
        const days   = I18n.tArr("common.calendar.days_long")
        const months = I18n.tArr("common.calendar.months_long")
        const ofWord = I18n.t("common.calendar.of", "de")
        const d = root.date
        const dayStr   = (days && days.length > d.getDay()) ? days[d.getDay()] : d.toLocaleDateString(Qt.locale(), "dddd")
        const monthStr = (months && months.length > d.getMonth()) ? months[d.getMonth()] : d.toLocaleDateString(Qt.locale(), "MMMM")
        return dayStr + " " + d.getDate() + " " + ofWord + " " + monthStr
    }

    Row {
        id: dateRow
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: clockRow.bottom
        anchors.topMargin: Math.round(-16 * root.scaleFactor)
        z: 2
        spacing: Math.round(6 * root.scaleFactor)

        Text {
            id: dateText
            text: root._dateStr
            font.pointSize: Math.round(18 * root.scaleFactor)
            font.family: Theme.fontFamily
            color: Theme.text
            opacity: 0.75
            anchors.verticalCenter: parent.verticalCenter
        }

        Row {
            id: weatherBlock
            visible: WeatherConfig.enabled && WeatherService.currentTemp !== undefined && !isNaN(WeatherService.currentTemp)
            spacing: Math.round(4 * root.scaleFactor)
            anchors.verticalCenter: parent.verticalCenter

            Text {
                text: Math.round(WeatherService.currentTemp) + "°"
                font.pointSize: Math.round(18 * root.scaleFactor)
                font.family: Theme.fontFamily
                color: Theme.text
                opacity: 0.75
                anchors.verticalCenter: parent.verticalCenter
            }

            Image {
                width: Math.round(18 * root.scaleFactor)
                height: Math.round(18 * root.scaleFactor)
                sourceSize: Qt.size(width, height)
                source: WeatherService.iconPath
                anchors.verticalCenter: parent.verticalCenter
                layer.enabled: !WeatherConfig.useColoredIcons
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: Theme.text
                }
                opacity: 0.75
            }
        }
    }
}
