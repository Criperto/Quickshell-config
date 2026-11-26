// SudoAskDialog.qml — GUI askpass para sudo vía IPC (`asksudo`).

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Item {
    id: sudoRoot

    property string currentUser: ""
    property string promptText: I18n.t("common.auth.sudo")
    property string fifoPath: ""
    property var requestQueue: []
    property bool _authVisible: false

    function processNextRequest() {
        if (requestQueue.length > 0) {
            var nextReq = requestQueue[0];
            currentUser = nextReq.user;
            promptText = nextReq.prompt;
            fifoPath = nextReq.fifo;

            _authVisible = true;
            if (authShellLoader.item) {
                authShellLoader.item.resetAndFocus();
            }
        } else {
            currentUser = "";
            promptText = I18n.t("common.auth.sudo");
            fifoPath = "";
            _authVisible = false;
        }
    }

    function closeWith(pass) {
        if (authShellLoader.item) {
            authShellLoader.item.stopFocusTimer();
        }
        if (fifoPath !== "") {
            fifoWriter.command = ["sh", "-c", "head -n 1 > \"$1\"", "sh", fifoPath];
            fifoWriter.running = true;
            fifoWriter.write(pass + "\n");
        } else {
            _authVisible = false;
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
            requestQueue.shift();
            processNextRequest();
        }
    }

    Component.onDestruction: {
        if (fifoWriter.running) fifoWriter.running = false;
    }

    LazyLoader {
        id: authShellLoader
        active: sudoRoot._authVisible

        AuthDialogShell {
            id: authShell
            visible: sudoRoot._authVisible

            namespaceName: "qs-asksudo"
            titleText: sudoRoot.promptText
            elideTitle: true
            clearOnSubmit: false

            onSubmitted: password => sudoRoot.closeWith(password)
            onCancelled: sudoRoot.closeWith("")

            headerExtra: Rectangle {
                visible: sudoRoot.currentUser !== ""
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
                    font { pixelSize: 11; bold: true; family: Theme.fontFamily }
                }
            }
        }
    }
}
