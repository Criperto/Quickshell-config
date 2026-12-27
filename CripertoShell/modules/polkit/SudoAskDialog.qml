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
    property bool _submitting: false
    readonly property bool _shouldDisplay: sudoRoot._authVisible && !OverlayManager.isLocked && OverlayManager.activeAuthId === "sudoask"

    on_AuthVisibleChanged: {
        if (sudoRoot._authVisible) {
            OverlayManager.acquireBlocker("sudoask", OverlayManager.tierSystem);
            OverlayManager.enterAuthQueue("sudoask");
        } else {
            OverlayManager.releaseBlocker("sudoask");
        }
    }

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
        if (_submitting) return;
        _submitting = true;
        if (authShellLoader.item) {
            authShellLoader.item.stopFocusTimer();
        }
        if (fifoPath !== "") {
            fifoWriter.command = ["sh", "-c", "[ -p \"$1\" ] && head -n 1 > \"$1\"", "sh", fifoPath];
            fifoWriter.running = true;
            fifoWriter.write(pass + "\n");
        } else {
            _authVisible = false;
            _submitting = false;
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
                _submitting = false;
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
            _submitting = false;
            processNextRequest();
        }
    }

    Component.onDestruction: {
        if (fifoWriter.running) fifoWriter.running = false;
        OverlayManager.releaseBlocker("sudoask");
    }

    LazyLoader {
        id: authShellLoader
        active: sudoRoot._shouldDisplay

        AuthDialogShell {
            id: authShell
            visible: sudoRoot._shouldDisplay

            namespaceName: "qs-asksudo"
            titleText: I18n.t("common.auth.sudo")
            subtitleText: (sudoRoot.promptText !== "" && sudoRoot.promptText !== titleText)
                ? sudoRoot.promptText
                : ""
            elideTitle: true
            clearOnSubmit: false

            onSubmitted: password => sudoRoot.closeWith(password)
            onCancelled: sudoRoot.closeWith("")

            headerExtra: Rectangle {
                visible: sudoRoot.currentUser !== ""
                Layout.maximumWidth: 140
                implicitWidth: Math.min(140, userText.implicitWidth + 18)
                implicitHeight: 28
                radius: Theme.radiusMd
                color: Theme.tint(Theme.accent, 0.14)

                Text {
                    id: userText
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, 122)
                    text: sudoRoot.currentUser
                    color: Theme.readableOn(Theme.accent, Theme.surfaceCard, 4.5)
                    elide: Text.ElideRight
                    font { pixelSize: Theme.fontSizeBodySecondary; bold: true; family: Theme.fontFamily }
                }
            }
        }
    }
}
