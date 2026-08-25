// ─────────────────────────────────────────────────────────────────────────────
// LockPasswordArea.qml — Área interactiva de contraseña, puntos animados y estado
// ─────────────────────────────────────────────────────────────────────────────
import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import quickshell 1.0

ColumnLayout {
    id: root

    required property LockContext context
    property real scaleFactor: 1.0
    signal typingStarted()

    spacing: Math.round(8 * root.scaleFactor)

    readonly property real pillHeight: Math.round(42 * root.scaleFactor)
    readonly property real pillWidth: Math.round(360 * root.scaleFactor)
    readonly property real btnWidth: Math.round(42 * root.scaleFactor)
    readonly property real dotSize: Math.round(10 * root.scaleFactor)

    function forcePasswordFocus() {
        passwordBox.forceActiveFocus()
    }

    RowLayout {
        id: passwordRow
        Layout.alignment: Qt.AlignHCenter
        spacing: 0
        clip: true

        // ── Rectángulo izquierdo de la píldora — contiene el input y dots ──
        Rectangle {
            implicitWidth: root.pillWidth
            implicitHeight: root.pillHeight
            radius: root.pillHeight / 2
            topRightRadius: 0
            bottomRightRadius: 0
            color: Qt.hsva(Theme.surface.hsvHue,
                           Theme.surface.hsvSaturation,
                           Theme.surface.hsvValue + 0.1,
                           0.75)
            clip: true

            // Placeholder visible cuando el TextInput está vacío
            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: Math.round(16 * root.scaleFactor)
                visible: passwordBox.text === ""
                text: I18n.t("common.auth.password_placeholder")
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                               Theme.text.hsvValue, 0.40)
                font {
                    family: Theme.fontFamily
                    pixelSize: Math.round(13 * root.scaleFactor)
                }
            }

            // TextInput invisible — captura pulsaciones de teclas
            TextInput {
                id: passwordBox
                property int prevLength: 0
                property bool capsLockOn: false

                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: Math.round(16 * root.scaleFactor)
                anchors.right: parent.right
                anchors.rightMargin: Math.round(16 * root.scaleFactor)
                echoMode: TextInput.Password
                opacity: 0
                color: Theme.text
                focus: true
                enabled: !root.context.unlockInProgress
                selectionColor: Qt.hsva(Theme.accent.hsvHue,
                                        Theme.accent.hsvSaturation,
                                        Theme.accent.hsvValue, 0.5)

                onTextChanged: {
                    root.context.currentText = this.text
                    if (this.text.length === 1) {
                        root.typingStarted()
                    }
                    Qt.callLater(function() { prevLength = text.length })
                }
                onAccepted: root.context.tryUnlock()

                Keys.onPressed: (event) => {
                    if (event.text.length === 1) {
                        const ch = event.text
                        const isLetter = ch.toLowerCase() !== ch.toUpperCase()
                        if (isLetter) {
                            const shifted = !!(event.modifiers & Qt.ShiftModifier)
                            const upper   = ch === ch.toUpperCase()
                            capsLockOn = shifted ? !upper : upper
                        }
                    }
                }

                font {
                    family: Theme.fontFamily
                    pixelSize: Math.round(13 * root.scaleFactor)
                }

                Connections {
                    target: root.context
                    function onCurrentTextChanged() {
                        if (passwordBox.text !== root.context.currentText) {
                            passwordBox.text = root.context.currentText
                        }
                    }
                }
            }

            // ── PUNTOS ANIMADOS ──
            Row {
                anchors.left: parent.left
                anchors.leftMargin: Math.round(16 * root.scaleFactor)
                anchors.verticalCenter: parent.verticalCenter
                spacing: Math.round(3 * root.scaleFactor)
                visible: passwordBox.text.length > 0

                Repeater {
                    model: passwordBox.text.length
                    delegate: Rectangle {
                        id: dot
                        readonly property bool isNew:
                            index === passwordBox.text.length - 1 &&
                            passwordBox.text.length > passwordBox.prevLength

                        width: root.dotSize
                        height: root.dotSize
                        radius: root.dotSize / 2
                        color: Theme.text
                        scale: isNew ? 0 : 1

                        Component.onCompleted: { if (isNew && Theme.animationsEnabled) dotAnim.start() }

                        NumberAnimation {
                            id: dotAnim
                            target: dot
                            property: "scale"
                            from: 0; to: 1; duration: 200
                            easing.type: Easing.OutBack
                            easing.overshoot: 2.0
                        }
                    }
                }
            }
        }

        // ── Rectángulo derecho de la píldora — botón de desbloqueo ──
        Rectangle {
            implicitWidth: root.btnWidth
            implicitHeight: root.pillHeight
            radius: root.pillHeight / 2
            topLeftRadius: 0
            bottomLeftRadius: 0
            enabled: !root.context.unlockInProgress && root.context.currentText !== ""
            color: unlockHov.hovered
                ? Qt.hsva(Theme.surface.hsvHue,
                          Theme.surface.hsvSaturation,
                          Math.min(1, Theme.surface.hsvValue + 0.2),
                          0.90)
                : Qt.hsva(Theme.surface.hsvHue,
                          Theme.surface.hsvSaturation,
                          Theme.surface.hsvValue + 0.1,
                          0.75)

            Behavior on color {
                enabled: Theme.animationsEnabled
                ColorAnimation { duration: 120 }
            }

            Image {
                id: sendIcon
                source: Theme.iconsPath + "send.svg"
                sourceSize: Qt.size(Math.round(18 * root.scaleFactor), Math.round(18 * root.scaleFactor))
                width: Math.round(18 * root.scaleFactor)
                height: Math.round(18 * root.scaleFactor)
                anchors.centerIn: parent
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1
                    colorizationColor: parent.enabled
                        ? Theme.accent
                        : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.45)
                    Behavior on colorizationColor {
                        enabled: Theme.animationsEnabled
                        ColorAnimation { duration: 150 }
                    }
                }
            }

            HoverHandler { id: unlockHov }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.context.tryUnlock()
            }
        }
    }

    // ── MENSAJES DE ESTADO (Error y Caps Lock) ──
    ColumnLayout {
        Layout.alignment: Qt.AlignHCenter
        spacing: 4

        // Error: Contraseña incorrecta con animación Shake
        Item {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: errorText.implicitWidth
            Layout.preferredHeight: errorText.implicitHeight

            Text {
                id: errorText
                visible: root.context.showFailure
                text: I18n.t("common.auth.password_wrong")
                color: Theme.danger
                font {
                    family: Theme.fontFamily
                    pixelSize: Math.round(12 * root.scaleFactor)
                    bold: true
                }
                onVisibleChanged: { if (visible && Theme.animationsEnabled) shakeAnim.start() }

                SequentialAnimation {
                    id: shakeAnim
                    NumberAnimation { target: shakeTx; property: "x"; to: -8; duration: 45; easing.type: Easing.OutQuad }
                    NumberAnimation { target: shakeTx; property: "x"; to:  8; duration: 45; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: shakeTx; property: "x"; to: -6; duration: 45; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: shakeTx; property: "x"; to:  6; duration: 45; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: shakeTx; property: "x"; to: -3; duration: 40; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: shakeTx; property: "x"; to:  0; duration: 40; easing.type: Easing.InQuad }
                }
                transform: Translate { id: shakeTx; x: 0 }
            }
        }

        // Aviso de Bloqueo de Mayúsculas (Caps Lock)
        Item {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: capsText.implicitWidth
            Layout.preferredHeight: capsText.implicitHeight

            Text {
                id: capsText
                visible: passwordBox.capsLockOn
                text: I18n.t("lockscreen.capslock_on")
                color: Theme.warning
                font {
                    family: Theme.fontFamily
                    pixelSize: Math.round(12 * root.scaleFactor)
                }
            }
        }
    }
}
