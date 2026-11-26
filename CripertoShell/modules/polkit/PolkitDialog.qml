// PolkitDialog.qml — Agente de autenticación Polkit nativo embebido en el shell principal.

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Polkit
import CripertoShell 1.0

Item {
    id: polkitRoot

    property bool identityMenuOpen: false
    property bool showFailureText: false
    property bool _authVisible: false

    PolkitAgent {
        id: polkitAgent

        onAuthenticationRequestStarted: {
            identityMenuOpen = false;
            showFailureText = false;
            polkitRoot._authVisible = true;
            if (authShellLoader.item) {
                authShellLoader.item.resetAndFocus();
            }
        }
        onFlowChanged: {
            if (flow === null) {
                if (authShellLoader.item) {
                    authShellLoader.item.stopFocusTimer();
                }
                polkitRoot._authVisible = false;
            }
        }
    }

    Timer {
        id: failureTimer
        interval: 2500
        repeat: false
        onTriggered: polkitRoot.showFailureText = false
    }

    Connections {
        target: polkitAgent.flow
        enabled: polkitAgent.flow !== null

        function onAuthenticationSucceeded() {
            successTimer.start();
        }

        function onAuthenticationFailed() {
            if (authShellLoader.item) {
                authShellLoader.item.triggerShake();
            }
            polkitRoot.showFailureText = true;
            failureTimer.restart();
        }

        function onAuthenticationRequestCancelled() {
            polkitRoot._authVisible = false;
        }
    }

    Timer {
        id: successTimer
        interval: 600
        repeat: false
        onTriggered: polkitRoot._authVisible = false
    }

    Component.onDestruction: {
        failureTimer.stop();
        successTimer.stop();
    }

    LazyLoader {
        id: authShellLoader
        active: polkitRoot._authVisible

        AuthDialogShell {
            id: authShell
            visible: polkitRoot._authVisible

            namespaceName: "qs-polkit"
            titleText: I18n.t("common.auth.required")
            showFailureText: polkitRoot.showFailureText
            responseVisible: polkitAgent.flow !== null && polkitAgent.flow.responseVisible
            acceptSucceeded: polkitAgent.flow !== null && polkitAgent.flow.isCompleted && polkitAgent.flow.isSuccessful
            clearOnSubmit: true

            onPasswordEdited: polkitRoot.showFailureText = false
            onSubmitted: password => {
                if (polkitAgent.flow) {
                    polkitAgent.flow.submit(password);
                }
            }
            onCancelled: {
                if (polkitAgent.flow) {
                    polkitAgent.flow.cancelAuthenticationRequest();
                }
                polkitRoot._authVisible = false;
            }

        headerExtra: Rectangle {
            visible: polkitAgent.flow !== null && polkitAgent.flow.identities.length > 1
            implicitWidth: identityRow.implicitWidth + 16
            implicitHeight: 28
            radius: 10
            color: identityMa.pressed
                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.12)
                : identityHov.containsMouse
                    ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
                    : "transparent"
            border.color: identityHov.containsMouse
                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.30)
                : Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.15)
            border.width: 1
            scale: identityMa.pressed ? 0.94 : 1.0

            HoverHandler { id: identityHov }

            RowLayout {
                id: identityRow
                anchors.centerIn: parent
                spacing: 4

                Text {
                    text: polkitAgent.flow ? (polkitAgent.flow.selectedIdentity ? polkitAgent.flow.selectedIdentity.displayName : "") : ""
                    color: identityHov.containsMouse ? Theme.text : Theme.muted
                    elide: Text.ElideRight
                    Layout.maximumWidth: 120
                    font { pixelSize: 12; family: Theme.fontFamily }
                }

                Image {
                    id: identityChevron
                    property real identityChevronAngle: 0
                    width: 14
                    height: 14
                    source: Theme.iconsPath + "chevron-down.svg"
                    sourceSize: Qt.size(14, 14)
                    rotation: identityChevronAngle
                    layer.enabled: !GamemodeService.gamemodeActive
                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: identityHov.containsMouse ? Theme.text : Theme.muted
                    }
                }
            }

            MouseArea {
                id: identityMa
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: polkitRoot.identityMenuOpen = !polkitRoot.identityMenuOpen
            }

            Behavior on color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 100 }
            }
            Behavior on border.color {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                ColorAnimation { duration: 100 }
            }
            Behavior on scale {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 200; easing.type: Easing.OutBack }
            }

            NumberAnimation {
                id: chevronOpenAnim
                target: identityChevron
                property: "identityChevronAngle"
                from: 0; to: 180; duration: 220; easing.type: Easing.InOutQuad
            }

            NumberAnimation {
                id: chevronCloseAnim
                target: identityChevron
                property: "identityChevronAngle"
                from: 180; to: 360; duration: 220; easing.type: Easing.InOutQuad
                onFinished: identityChevron.identityChevronAngle = 0
            }

            Connections {
                target: polkitRoot
                function onIdentityMenuOpenChanged() {
                    if (polkitRoot.identityMenuOpen) {
                        chevronCloseAnim.stop();
                        identityChevron.identityChevronAngle = 0;
                        chevronOpenAnim.start();
                    } else {
                        chevronOpenAnim.stop();
                        identityChevron.identityChevronAngle = 180;
                        chevronCloseAnim.start();
                    }
                }
            }
        }

        // Dropdown de identidades
        Item {
            id: identityListContainer
            Layout.fillWidth: true
            Layout.preferredHeight: 0
            clip: true
            visible: polkitAgent.flow !== null && polkitAgent.flow.identities.length > 1
            opacity: polkitRoot.identityMenuOpen ? 1 : 0

            ColumnLayout {
                id: identityListCol
                width: parent.width
                spacing: 2

                Repeater {
                    model: polkitAgent.flow ? polkitAgent.flow.identities : []

                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        readonly property bool isCurrent: polkitAgent.flow !== null && polkitAgent.flow.selectedIdentity === modelData

                        Layout.fillWidth: true
                        implicitHeight: 30
                        radius: 6
                        color: isCurrent
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                            : idItemHov.containsMouse
                                ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07)
                                : "transparent"

                        HoverHandler { id: idItemHov }

                        RowLayout {
                            spacing: 8
                            anchors { fill: parent; leftMargin: 10; rightMargin: 8 }

                            Rectangle {
                                width: 6; height: 6; radius: 3
                                color: isCurrent ? Theme.accent : "transparent"
                                border.color: isCurrent ? "transparent" : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.25)
                                border.width: 1
                            }

                            Text {
                                text: modelData.displayName
                                color: isCurrent ? Theme.accent : Theme.text
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                font { pixelSize: 12; bold: isCurrent; family: Theme.fontFamily }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (!isCurrent && polkitAgent.flow) {
                                    polkitAgent.flow.selectedIdentity = modelData;
                                    authShell.clearPassword();
                                }
                                polkitRoot.identityMenuOpen = false;
                            }
                        }

                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 100 }
                        }
                    }
                }
            }

            Behavior on Layout.preferredHeight {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
            }

            states: State {
                name: "open"
                when: polkitRoot.identityMenuOpen
                PropertyChanges {
                    target: identityListContainer
                    Layout.preferredHeight: identityListCol.implicitHeight
                }
            }

            Behavior on opacity {
                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                NumberAnimation { duration: 120 }
            }
        }

        // Mensaje del flow
        Text {
            visible: text !== ""
            text: polkitAgent.flow ? polkitAgent.flow.message : ""
            color: Theme.text
            opacity: 0.85
            wrapMode: Text.WordWrap
            horizontalAlignment: Text.AlignHCenter
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true
            font { pixelSize: 13; family: Theme.fontFamily }
        }

        // Mensaje de error suplementario
        Text {
            visible: polkitAgent.flow !== null && polkitAgent.flow.supplementaryMessage !== ""
            text: polkitAgent.flow ? polkitAgent.flow.supplementaryMessage : ""
            color: polkitAgent.flow && polkitAgent.flow.supplementaryIsError ? Qt.hsva(0, 0.8, 0.9, 1) : Theme.muted
            wrapMode: Text.WordWrap
            horizontalAlignment: Text.AlignHCenter
            Layout.alignment: Qt.AlignHCenter
            Layout.fillWidth: true
            font { pixelSize: 12; family: Theme.fontFamily }
        }
    }
    }
}
