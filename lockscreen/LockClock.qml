// ─────────────────────────────────────────────────────────────────────────────
// LockClock.qml — Reloj animado tipo split-flap / reel y fecha internacionalizada
// ─────────────────────────────────────────────────────────────────────────────
import QtQuick
import QtQuick.Layouts
import quickshell 1.0

Item {
    id: root

    property real scaleFactor: 1.0
    property var date: new Date()

    implicitWidth: mainCol.implicitWidth
    implicitHeight: mainCol.implicitHeight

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

    // ── Helper: componente reutilizable para un solo dígito animado ──
    component ClockDigit: Item {
        id: digitRoot
        property string digit: "0"
        property int staggerDelay: 0
        property real digitScale: root.scaleFactor

        width: heightRef.implicitWidth
        height: heightRef.implicitHeight
        clip: true

        // Medidor de referencia de tamaño fijo
        Text {
            id: heightRef
            text: "0"
            visible: false
            font.pixelSize: Math.round(100 * digitRoot.digitScale)
            font.family: Theme.fontFamilyDisplay
            font.bold: true
            renderType: Text.NativeRendering
        }

        // ── Texto actual (visible en reposo) ──
        Text {
            id: currentText
            text: ""
            anchors.horizontalCenter: parent.horizontalCenter
            y: 0
            opacity: 1
            font.pixelSize: Math.round(100 * digitRoot.digitScale)
            font.family: Theme.fontFamilyDisplay
            font.bold: true
            color: Theme.text
            renderType: Text.NativeRendering
            transform: Translate { id: currentTrans; y: 0 }
        }

        // ── Texto entrante (arriba del actual, aplastado) ──
        Text {
            id: incomingText
            text: ""
            anchors.horizontalCenter: parent.horizontalCenter
            y: 0
            opacity: 0
            font.pixelSize: Math.round(100 * digitRoot.digitScale)
            font.family: Theme.fontFamilyDisplay
            font.bold: true
            color: Theme.text
            renderType: Text.NativeRendering
            transform: Translate { id: incomingTrans; y: 0 }
        }

        // ── Animación de transición (fold/reel) ──
        SequentialAnimation {
            id: digitAnim
            property string nextDigit: ""

            PauseAnimation { duration: digitRoot.staggerDelay }

            ScriptAction {
                script: {
                    incomingText.text = digitAnim.nextDigit
                    incomingTrans.y   = -digitRoot.height * 0.4
                    incomingText.opacity = 0
                    currentTrans.y    = 0
                    currentText.opacity  = 1
                }
            }

            ParallelAnimation {
                // Outgoing cae hacia abajo y desaparece
                NumberAnimation {
                    target: currentTrans
                    property: "y"
                    to: digitRoot.height * 0.4
                    duration: 260
                    easing.type: Easing.InQuad
                }
                NumberAnimation {
                    target: currentText
                    property: "opacity"
                    to: 0
                    duration: 200
                    easing.type: Easing.InQuad
                }

                // Incoming entra desde arriba
                NumberAnimation {
                    target: incomingTrans
                    property: "y"
                    to: 0
                    duration: 320
                    easing.type: Easing.OutQuad
                }
                NumberAnimation {
                    target: incomingText
                    property: "opacity"
                    to: 1
                    duration: 240
                    easing.type: Easing.OutQuad
                }
            }

            ScriptAction {
                script: {
                    currentText.text    = digitAnim.nextDigit
                    currentTrans.y      = 0
                    currentText.opacity = 1
                    incomingText.text   = ""
                    incomingTrans.y     = 0
                    incomingText.opacity = 0
                }
            }
        }

        onDigitChanged: {
            if (currentText.text === "") {
                currentText.text = digit
                return
            }
            if (digit !== currentText.text && digit !== digitAnim.nextDigit) {
                digitAnim.nextDigit = digit
                if (Theme.animationsEnabled) {
                    digitAnim.restart()
                } else {
                    currentText.text = digit
                }
            }
        }

        Component.onCompleted: {
            currentText.text = digit
        }
    }

    ColumnLayout {
        id: mainCol
        anchors.centerIn: parent
        spacing: Math.round(-12 * root.scaleFactor)

        // ── FILA DEL RELOJ: H1 H2 : M1 M2 ──
        RowLayout {
            id: clockRow
            Layout.alignment: Qt.AlignHCenter
            spacing: Math.round(6 * root.scaleFactor)

            ClockDigit {
                id: h1Digit
                digit: root.h1
                staggerDelay: 0
                digitScale: root.scaleFactor
            }
            ClockDigit {
                id: h2Digit
                digit: root.h2
                staggerDelay: 50
                digitScale: root.scaleFactor
            }

            // ── Colon estático pulsante ──
            Text {
                id: colonText
                Layout.alignment: Qt.AlignVCenter
                Layout.leftMargin: Math.round(2 * root.scaleFactor)
                Layout.rightMargin: Math.round(2 * root.scaleFactor)
                text: ":"
                font.pixelSize: Math.round(84 * root.scaleFactor)
                font.family: Theme.fontFamilyDisplay
                font.bold: true
                color: Theme.text
                opacity: 0.8
                renderType: Text.NativeRendering

                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    running: Theme.animationsEnabled
                    NumberAnimation { to: 0.35; duration: 900; easing.type: Easing.InOutQuad }
                    NumberAnimation { to: 0.90; duration: 900; easing.type: Easing.InOutQuad }
                }
            }

            ClockDigit {
                id: m1Digit
                digit: root.m1
                staggerDelay: 100
                digitScale: root.scaleFactor
            }
            ClockDigit {
                id: m2Digit
                digit: root.m2
                staggerDelay: 150
                digitScale: root.scaleFactor
            }
        }

        // ── FECHA INTERNACIONALIZADA ──
        Text {
            id: dateText
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            font.pixelSize: Math.round(16 * root.scaleFactor)
            font.family: Theme.fontFamily
            color: Theme.text
            opacity: 0.80
            text: {
                const days   = I18n.tArr("common.calendar.days_long")
                const months = I18n.tArr("common.calendar.months_long")
                const ofWord = I18n.t("common.calendar.of", "de")
                const d = root.date
                const dayStr   = (days && days.length > d.getDay()) ? days[d.getDay()] : d.toLocaleDateString(Qt.locale(), "dddd")
                const monthStr = (months && months.length > d.getMonth()) ? months[d.getMonth()] : d.toLocaleDateString(Qt.locale(), "MMMM")
                return dayStr.charAt(0).toUpperCase() + dayStr.slice(1) + ", " + d.getDate() + " " + ofWord + " " + monthStr
            }
        }
    }
}
