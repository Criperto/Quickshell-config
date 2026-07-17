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

    // 📋 Cola de peticiones pendientes
    property var requestQueue: []
    
    // 🔍 Petición activa (siempre la primera de la cola)
    readonly property var currentRequest: requestQueue.length > 0 ? requestQueue[0] : null

    // 🔄 Propiedades reactivas vinculadas al elemento actual de la cola
    property string currentUser: currentRequest ? currentRequest.user : ""
    property string promptText: currentRequest ? currentRequest.prompt : I18n.t("common.auth.sudo")
    property string fifoPath: currentRequest ? currentRequest.fifo : ""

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

        function ask(fifo: string, prompt: string, user: string): void {
            // 1. Crear el objeto con los datos de la nueva petición
            var newRequest = {
                fifo: fifo,
                prompt: prompt && prompt.length > 0 ? prompt : I18n.t("common.auth.sudo"),
                user: user || ""
            };

            // 2. Agregar a la cola y reasignar para forzar la actualización en QML
            var queue = sudoRoot.requestQueue;
            queue.push(newRequest);
            sudoRoot.requestQueue = queue;

            // 3. Si es la única petición en la cola, mostrar la UI de inmediato
            if (sudoRoot.requestQueue.length === 1) {
                passwordInput.text = "";
                sudoWin.visible = true;
                focusTimer.start();
                Qt.callLater(function() {
                    passwordInput.forceActiveFocus();
                });
            }
        }

        function cancelAsk(): void {
            sudoRoot.closeWith("");
        }
    }

    Process {
        id: fifoWriter

        stdinEnabled: true
        onExited: {
            // 1. Remover de la cola la petición que acaba de ser procesada
            var queue = sudoRoot.requestQueue;
            queue.shift();
            sudoRoot.requestQueue = queue;

            // 2. Evaluar si quedan más procesos sudo en espera
            if (sudoRoot.requestQueue.length > 0) {
                passwordInput.text = "";
                focusTimer.start();
                Qt.callLater(function() {
                    passwordInput.forceActiveFocus();
                });
            } else {
                // Si la cola quedó vacía, ocultar la interfaz por completo
                sudoWin.visible = false;
            }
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
                radius: 20
                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 0.88)
                layer.enabled: true

                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: "#BB000000"
                    shadowBlur: 0.7
                    shadowVerticalOffset: 10
                    shadowHorizontalOffset: 0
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

                    // Pill con nombre de usuario — siempre visible
                    Rectangle {
                        visible: sudoRoot.currentUser !== ""
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: userText.implicitWidth + 20
                        implicitHeight: 28
                        radius: 8
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)

                        Text {
                            id: userText

                            anchors.centerIn: parent
                            text: sudoRoot.currentUser
                            color: Theme.muted
                            elide: Text.ElideRight

                            font {
                                pixelSize: 12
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

                // ── Botones: Cancelar + Aceptar ───────────────────────────────
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 38
                        radius: 20
                        color: cancelHov.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.06)

                        HoverHandler {
                            id: cancelHov
                        }

                        Text {
                            anchors.centerIn: parent
                            text: I18n.t("common.actions.cancel")
                            color: Theme.text

                            font {
                                pixelSize: 14
                                family: Theme.fontFamily
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: sudoRoot.closeWith("")
                        }

                        Behavior on color {
                            enabled: !GamemodeService.gamemodeActive
                            
                            ColorAnimation {
                                duration: 100
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 38
                        radius: 20
                        opacity: passwordInput.text.length > 0 ? 1 : 0.5
                        color: acceptHov.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.1), 0.7) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)

                        HoverHandler {
                            id: acceptHov
                        }

                        Text {
                            anchors.centerIn: parent
                            text: I18n.t("common.actions.accept")
                            color: Theme.text

                            font {
                                pixelSize: 14
                                bold: true
                                family: Theme.fontFamily
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: passwordInput.text.length > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                if (passwordInput.text.length > 0)
                                    sudoRoot.closeWith(passwordInput.text);
                            }
                        }

                        Behavior on opacity {
                            enabled: !GamemodeService.gamemodeActive
                            
                            NumberAnimation {
                                duration: 100
                            }
                        }

                        Behavior on color {
                            enabled: !GamemodeService.gamemodeActive
                            
                            ColorAnimation {
                                duration: 150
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
