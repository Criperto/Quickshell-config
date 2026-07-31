// ─────────────────────────────────────────────────────────────────────────────
// SudoAskDialog.qml — GUI askpass para sudo (variante de PolkitDialog).
// Embebido en el shell. Se muestra cuando el script `asksudo` invoca IPC.
// Diferencias vs PolkitDialog:
//   - No usa Quickshell.Services.Polkit (sudo no expone agente nativo).
//   - Recibe prompt/usuario/FIFO via IPC; submit escribe password al FIFO.
//   - Pill de usuario siempre visible (top-right, sin dropdown).
//   - Sin shake/failure: sudo no reintenta dentro del mismo askpass.
// ─────────────────────────────────────────────────────────────────────────────
import ".."
import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import quickshell 1.0

Item {
    id: sudoRoot

    property string currentUser: ""
    property string promptText: I18n.t("common.auth.sudo")
    property string fifoPath: ""

    // 📋 Cola de peticiones pendientes (Array JS estándar)
    property var requestQueue: []

    // 🔄 Función imperativa para procesar la siguiente petición en cola
    function processNextRequest() {
        if (requestQueue.length > 0) {
            var nextReq = requestQueue[0];
            currentUser = nextReq.user;
            promptText = nextReq.prompt;
            fifoPath = nextReq.fifo;

            passwordInput.text = "";
            sudoWin.visible = true;
            focusTimer.start();
            Qt.callLater(function() {
                passwordInput.forceActiveFocus();
            });
        } else {
            // Si la cola está vacía, limpiamos todo y cerramos la UI
            currentUser = "";
            promptText = I18n.t("common.auth.sudo");
            fifoPath = "";
            sudoWin.visible = false;
        }
    }

    function closeWith(pass) {
        focusTimer.stop();
        if (fifoPath !== "") {
            fifoWriter.command = ["sh", "-c", "head -n 1 > \"$1\"", "sh", fifoPath];
            fifoWriter.running = true;
            fifoWriter.write(pass + "\n");
        } else {
            sudoWin.visible = false;
        }
    }

    IpcHandler {
        target: "asksudo"

        function ask(fifo: string, prompt: string, user: string) {
            var newRequest = {
                fifo: fifo,
                prompt: prompt && prompt.length > 0 ? prompt : I18n.t("common.auth.sudo"),
                user: user || ""
            };

            requestQueue.push(newRequest);

            // Si es la única petición (la cola estaba vacía), la procesamos de inmediato
            if (requestQueue.length === 1) {
                processNextRequest();
            }
        }

        function cancelAsk() {
            sudoRoot.closeWith("");
        }
    }

    Process {
        id: fifoWriter

        stdinEnabled: true
        onExited: {
            // 1. Removemos de la cola la petición que ya terminó
            requestQueue.shift();

            // 2. Procesamos el siguiente en la lista (o cerramos si no hay más)
            processNextRequest();
        }
    }

    // Reclama foco continuamente mientras está activo
    Timer {
        id: focusTimer

        interval: 100
        repeat: true
        running: false
        onTriggered: passwordInput.forceActiveFocus()
    }

    PanelWindow {
        id: sudoWin

        visible: false
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        WlrLayershell.namespace: "qs-asksudo"
        exclusionMode: ExclusionMode.Ignore
        color: "#60000000"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        // Absorbe clicks de fondo (no cierra — seguridad)
        MouseArea {
            anchors.fill: parent
            z: -1
        }

        Item {
            id: sudoCard

            width: Math.min(480, parent.width * 0.9)
            height: contentCol.implicitHeight + 32
            x: (parent.width - width) / 2
            y: (parent.height - height) / 2

            MouseArea {
                anchors.fill: parent
                z: -1
            }

            Rectangle {
                anchors.fill: parent
                radius: 16
                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.05), GamemodeService.gamemodeActive ? 1.0 : 0.90)
                layer.enabled: true

                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: "#D0000000"
                    shadowBlur: 0.8
                    shadowVerticalOffset: 12
                    shadowHorizontalOffset: 0
                }

                // Rastreador de Mouse para el brillo de fondo dinámico (Mouse Tracker Glow)
                MouseArea {
                    id: globalMouseTracker
                    anchors.fill: parent
                    hoverEnabled: true
                    propagateComposedEvents: true
                    acceptedButtons: Qt.NoButton
                }

                // Círculo de glow suave que sigue al cursor
                Rectangle {
                    z: -1
                    width: 320; height: 320; radius: 160
                    x: globalMouseTracker.mouseX - 160
                    y: globalMouseTracker.mouseY - 160
                    color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.04)
                    opacity: globalMouseTracker.containsMouse ? 1 : 0
                    Behavior on opacity {
                        enabled: Theme.animationsEnabled
                        NumberAnimation { duration: 300 }
                    }
                    layer.enabled: true
                    layer.effect: MultiEffect {
                        blurEnabled: true
                        blur: 0.9
                    }
                }
            }

            ColumnLayout {
                id: contentCol

                spacing: 16

                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                    margins: 16
                }

                // ── Header: ícono + título + pill de usuario ───────────────────
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Image {
                        width: 32
                        height: 32
                        source: Theme.iconsPath + "shield-lock.svg"
                        sourceSize: Qt.size(32, 32)
                        Layout.alignment: Qt.AlignTop
                        layer.enabled: true

                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: Theme.accent
                        }
                    }

                    Text {
                        text: sudoRoot.promptText
                        color: Theme.text
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        elide: Text.ElideRight

                        font {
                            pixelSize: 16
                            bold: true
                            family: Theme.fontFamily
                        }
                    }

                    // Pill con nombre de usuario — estilo Bento Badge (kitchen-sink-v2)
                    Rectangle {
                        visible: sudoRoot.currentUser !== ""
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: userText.implicitWidth + 20
                        implicitHeight: 28
                        radius: 10
                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.14)
                        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.25)
                        border.width: 1

                        Text {
                            id: userText

                            anchors.centerIn: parent
                            text: sudoRoot.currentUser
                            color: Theme.accent
                            elide: Text.ElideRight

                            font {
                                pixelSize: 11
                                bold: true
                                family: Theme.fontFamily
                            }
                        }
                    }
                }

                // ── Campo de contraseña (estilo LockSurface) ──────────────────
                Rectangle {
                    id: passwordPill

                    Layout.fillWidth: true
                    implicitHeight: 42
                    radius: 100
                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.1), 0.75)
                    clip: true

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        visible: passwordInput.text === ""
                        text: I18n.t("common.auth.password_placeholder")
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)

                        font {
                            family: Theme.fontFamily
                            pixelSize: 14
                        }
                    }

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
                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                        selectedTextColor: Theme.text
                        cursorDelegate: Component {
                            Rectangle {
                                width: 3
                                radius: 1.5
                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                            }
                        }
                        id: passwordInput

                        property int prevLength: 0

                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        echoMode: TextInput.Password
                        opacity: 0
                        color: Theme.text
                        focus: true
                        onTextChanged: {
                            Qt.callLater(function() {
                                prevLength = text.length;
                            });
                        }
                        onAccepted: {
                            sudoRoot.closeWith(text);
                        }

                        font {
                            family: Theme.fontFamily
                            pixelSize: 14
                        }
                    }

                    // Puntos animados (estilo LockSurface)
                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 3
                        visible: passwordInput.text.length > 0

                        Repeater {
                            model: passwordInput.text.length

                            delegate: Rectangle {
                                id: pwDot

                                readonly property bool isNew: index === passwordInput.text.length - 1 && passwordInput.text.length > passwordInput.prevLength

                                width: 12
                                height: 12
                                radius: 6
                                color: Theme.text
                                scale: isNew ? 0 : 1
                                Component.onCompleted: {
                                    if (isNew)
                                        pwDotAnim.start();
                                }

                                NumberAnimation {
                                    id: pwDotAnim

                                    target: pwDot
                                    property: "scale"
                                    from: 0
                                    to: 1
                                    duration: 220
                                    easing.type: Easing.OutBack
                                    easing.overshoot: 2.5
                                }
                            }
                        }
                    }
                }

                // ── Botones: Cancelar + Aceptar (Kitchen Sink V2 Spring Style) ─
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    // Cancelar (Secondary Spring Button - kitchen-sink-v2)
                    Rectangle {
                        id: btnCancel
                        Layout.fillWidth: true
                        implicitHeight: 36
                        radius: 10
                        color: cancelHov.containsMouse
                            ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                            : "transparent"
                        border.color: cancelHov.containsMouse
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.50)
                            : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.30)
                        border.width: 1

                        scale: cancelMa.pressed ? 0.94 : 1.0

                        Behavior on color {
                            enabled: Theme.animationsEnabled
                            ColorAnimation { duration: 120 }
                        }
                        Behavior on border.color {
                            enabled: Theme.animationsEnabled
                            ColorAnimation { duration: 120 }
                        }
                        Behavior on scale {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { duration: 200; easing.type: Easing.OutBack }
                        }

                        HoverHandler {
                            id: cancelHov
                        }

                        Text {
                            anchors.centerIn: parent
                            text: I18n.t("common.actions.cancel")
                            color: cancelHov.containsMouse ? Theme.text : Theme.muted
                            font {
                                pixelSize: 13
                                family: Theme.fontFamily
                            }
                            Behavior on color {
                                enabled: Theme.animationsEnabled
                                ColorAnimation { duration: 100 }
                            }
                        }

                        MouseArea {
                            id: cancelMa
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: sudoRoot.closeWith("")
                        }
                    }

                    // Aceptar (Primary Spring Button con Flash - kitchen-sink-v2)
                    Rectangle {
                        id: btnAccept
                        Layout.fillWidth: true
                        implicitHeight: 36
                        radius: 10
                        opacity: passwordInput.text.length > 0 ? 1.0 : 0.5
                        color: acceptMa.pressed
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.15), 0.55)
                            : acceptHov.containsMouse
                              ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                              : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24)

                        scale: acceptMa.pressed ? 0.92 : 1.0

                        Behavior on color {
                            enabled: Theme.animationsEnabled
                            ColorAnimation { duration: 100 }
                        }
                        Behavior on opacity {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { duration: 100 }
                        }
                        Behavior on scale {
                            enabled: Theme.animationsEnabled
                            NumberAnimation { duration: 250; easing.type: Easing.OutBack }
                        }

                        HoverHandler {
                            id: acceptHov
                        }

                        Rectangle {
                            id: flashAccept
                            anchors.fill: parent
                            radius: 10
                            color: Theme.accent
                            opacity: 0
                        }

                        SequentialAnimation {
                            id: animFlashAccept
                            NumberAnimation { target: flashAccept; property: "opacity"; to: 0.35; duration: 60 }
                            NumberAnimation { target: flashAccept; property: "opacity"; to: 0; duration: 200 }
                        }

                        Text {
                            anchors.centerIn: parent
                            text: I18n.t("common.actions.accept")
                            color: Theme.accent
                            font {
                                pixelSize: 13
                                bold: true
                                family: Theme.fontFamily
                            }
                        }

                        MouseArea {
                            id: acceptMa
                            anchors.fill: parent
                            cursorShape: passwordInput.text.length > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                if (passwordInput.text.length > 0) {
                                    animFlashAccept.restart();
                                    sudoRoot.closeWith(passwordInput.text);
                                }
                            }
                        }
                    }
                }

                Item {
                    implicitHeight: 2
                }
            }
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
