// ─────────────────────────────────────────────────────────────────────────────
// LockPasswordArea.qml — Campo de contraseña, píldora con dots animados y estado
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

    RowLayout {
        id: passwordRow
        layer.enabled: true
        layer.smooth: true
        spacing: 0
        clip: true
        Layout.alignment: Qt.AlignHCenter

        // ── Rectángulo izquierdo de la píldora — contiene el input ──
        Rectangle {
            implicitWidth: Math.round(400 * root.scaleFactor)
            implicitHeight: Math.round(42 * root.scaleFactor)
            radius: 100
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
                anchors.leftMargin: Math.round(12 * root.scaleFactor)
                visible: passwordBox.text === ""
                text: I18n.t("common.auth.password_placeholder")
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation,
                               Theme.text.hsvValue, 0.35)
                font {
                    family: Theme.fontFamily
                    pixelSize: Math.round(14 * root.scaleFactor)
                }
            }

            // TextInput invisible — recibe el foco y captura las teclas
            TextInput {
                id: passwordBox
                property int prevLength: 0
                property bool capsLockOn: false

                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: Math.round(12 * root.scaleFactor)
                anchors.right: parent.right
                anchors.rightMargin: Math.round(12 * root.scaleFactor)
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
                    pixelSize: Math.round(14 * root.scaleFactor)
                }

                Connections {
                    target: root.context
                    function onCurrentTextChanged() {
                        if (passwordBox.text !== root.context.currentText) {
                            passwordBox.text = root.context.currentText
                        }
                    }
                    function onActiveScreenChanged() {
                        Qt.callLater(function() {
                            if (passwordBox.enabled && root.visible) {
                                passwordBox.forceActiveFocus()
                            }
                        })
                    }
                }
            }

            // ── PUNTOS ANIMADOS ──
            Row {
                anchors.left: parent.left
                anchors.leftMargin: Math.round(12 * root.scaleFactor)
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

                        width: Math.round(12 * root.scaleFactor)
                        height: Math.round(12 * root.scaleFactor)
                        radius: width / 2
                        color: Theme.text
                        scale: isNew ? 0 : 1

                        Component.onCompleted: { if (isNew && Theme.animationsEnabled) dotAnim.start() }

                        NumberAnimation {
                            id: dotAnim
                            target: dot
                            property: "scale"
                            from: 0; to: 1; duration: 220
                            easing.type: Easing.OutBack
                            easing.overshoot: 2.5
                        }
                    }
                }
            }
        }

        // ── Rectángulo derecho de la píldora — botón de enviar ──
        Rectangle {
            implicitWidth: Math.round(40 * root.scaleFactor)
            implicitHeight: Math.round(42 * root.scaleFactor)
            radius: 100
            topLeftRadius: 0
            bottomLeftRadius: 0
            opacity: 1
            enabled: !root.context.unlockInProgress && root.context.currentText !== ""
            color: Qt.hsva(Theme.surface.hsvHue,
                           Theme.surface.hsvSaturation,
                           Theme.surface.hsvValue + 0.1,
                           0.75)

            Image {
                id: send
                source: Theme.iconsPath + "send.svg"
                sourceSize.width: width
                sourceSize.height: height
                anchors.centerIn: parent
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1
                    colorizationColor: parent.enabled
                        ? Qt.hsva(Theme.color1.hsvHue, Theme.color1.hsvSaturation, Theme.color1.hsvValue + 0.2, 1)
                        : Qt.hsva(Theme.color1.hsvHue, Theme.color1.hsvSaturation, Theme.color1.hsvValue - 0.2, 1)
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

    // ── MENSAJES DE ESTADO ──
    ColumnLayout {
        Layout.alignment: Qt.AlignHCenter
        spacing: 4

        // Error: contraseña incorrecta + shake horizontal
        Item {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth:  errorText.implicitWidth
            Layout.preferredHeight: errorText.implicitHeight

            Text {
                id: errorText
                visible: root.context.showFailure
                text: I18n.t("common.auth.password_wrong")
                color: Theme.color15
                font { family: Theme.fontFamily; pixelSize: Math.round(13 * root.scaleFactor) }
                onVisibleChanged: { if (visible && Theme.animationsEnabled) shakeAnim.start() }

                SequentialAnimation {
                    id: shakeAnim
                    NumberAnimation { target: shakeTx; property: "x"; to: -10; duration: 50; easing.type: Easing.OutQuad }
                    NumberAnimation { target: shakeTx; property: "x"; to:  10; duration: 50; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: shakeTx; property: "x"; to:  -8; duration: 50; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: shakeTx; property: "x"; to:   8; duration: 50; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: shakeTx; property: "x"; to:  -4; duration: 40; easing.type: Easing.InOutQuad }
                    NumberAnimation { target: shakeTx; property: "x"; to:   0; duration: 40; easing.type: Easing.InQuad }
                }
                transform: Translate { id: shakeTx; x: 0 }
            }
        }

        // Aviso de Caps Lock
        Item {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth:  capsText.implicitWidth
            Layout.preferredHeight: capsText.implicitHeight
            Text {
                id: capsText
                visible: passwordBox.capsLockOn
                text: I18n.t("lockscreen.capslock_on")
                color: Theme.color15
                font { family: Theme.fontFamily; pixelSize: Math.round(13 * root.scaleFactor) }
            }
        }
    }
}
