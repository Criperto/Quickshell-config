// PolkitDialog.qml — Agente de autenticación Polkit nativo embebido en el shell principal.

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Polkit
import CripertoShell 1.0

Item {
    id: polkitRoot

    property bool identityMenuOpen: false
    property bool showFailureText: false
    property bool _authVisible: false
    readonly property bool _shouldDisplay: polkitRoot._authVisible && !OverlayManager.isLocked && OverlayManager.activeAuthId === "polkit"

    on_AuthVisibleChanged: {
        if (polkitRoot._authVisible) {
            OverlayManager.acquireBlocker("polkit", OverlayManager.tierSystem);
            OverlayManager.enterAuthQueue("polkit");
        } else {
            OverlayManager.releaseBlocker("polkit");
        }
    }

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
        OverlayManager.releaseBlocker("polkit");
    }

    LazyLoader {
        id: authShellLoader
        active: polkitRoot._shouldDisplay

        AuthDialogShell {
            id: authShell
            visible: polkitRoot._shouldDisplay

            namespaceName: "qs-polkit"
            titleText: I18n.t("common.auth.required")
            subtitleText: polkitAgent.flow ? polkitAgent.flow.message : ""
            showFailureText: polkitRoot.showFailureText
            responseVisible: polkitAgent.flow !== null && polkitAgent.flow.responseVisible
            acceptSucceeded: polkitAgent.flow !== null && polkitAgent.flow.isCompleted && polkitAgent.flow.isSuccessful
            clearOnSubmit: true
            interceptEscape: polkitRoot.identityMenuOpen

            onEscapeIntercepted: polkitRoot.identityMenuOpen = false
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
                id: identityBadge

                readonly property bool canSwitch: polkitAgent.flow !== null && polkitAgent.flow.identities.length > 1
                readonly property string identityName: (polkitAgent.flow && polkitAgent.flow.selectedIdentity)
                    ? polkitAgent.flow.selectedIdentity.displayName
                    : ""

                visible: identityName !== ""
                implicitWidth: identityRow.implicitWidth + 18
                implicitHeight: 28
                radius: Theme.radiusMd
                activeFocusOnTab: canSwitch
                color: {
                    if (!canSwitch) return Theme.tint(Theme.accent, 0.14);
                    if (identityMa.pressed) return Theme.tint(Theme.accent, 0.22);
                    if (identityHov.hovered || polkitRoot.identityMenuOpen) return Theme.tint(Theme.accent, 0.16);
                    return Theme.tint(Theme.text, 0.07);
                }
                scale: (canSwitch && identityMa.pressed) ? 0.95 : 1.0

                HoverHandler {
                    id: identityHov
                    enabled: identityBadge.canSwitch
                }

                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: "transparent"
                    border.width: 1.5
                    border.color: Theme.borderFocus
                    visible: identityBadge.canSwitch && identityBadge.activeFocus
                }

                RowLayout {
                    id: identityRow
                    anchors.centerIn: parent
                    spacing: 5

                    Text {
                        text: identityBadge.identityName
                        color: identityBadge.canSwitch
                            ? ((identityHov.hovered || polkitRoot.identityMenuOpen) ? Theme.text : Theme.muted)
                            : Theme.readableOn(Theme.accent, Theme.surfaceCard, 4.5)
                        elide: Text.ElideRight
                        Layout.maximumWidth: 120
                        font {
                            pixelSize: Theme.fontSizeBodySecondary
                            bold: !identityBadge.canSwitch || polkitRoot.identityMenuOpen
                            family: Theme.fontFamily
                        }
                    }

                    QsIcon {
                        id: identityChevron
                        visible: identityBadge.canSwitch
                        width: 13
                        height: 13
                        source: Theme.iconsPath + "chevron-down.svg"
                        color: (identityHov.hovered || polkitRoot.identityMenuOpen) ? Theme.text : Theme.muted
                        rotation: polkitRoot.identityMenuOpen ? 180 : 0

                        Behavior on rotation {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            NumberAnimation { duration: 200; easing.type: Easing.InOutQuad }
                        }
                    }
                }

                MouseArea {
                    id: identityMa
                    anchors.fill: parent
                    enabled: identityBadge.canSwitch
                    cursorShape: identityBadge.canSwitch ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: polkitRoot.identityMenuOpen = !polkitRoot.identityMenuOpen
                }

                Keys.onReturnPressed: event => {
                    if (!identityBadge.canSwitch) return;
                    event.accepted = true;
                    polkitRoot.identityMenuOpen = !polkitRoot.identityMenuOpen;
                }
                Keys.onSpacePressed: event => {
                    if (!identityBadge.canSwitch) return;
                    event.accepted = true;
                    polkitRoot.identityMenuOpen = !polkitRoot.identityMenuOpen;
                }
                Keys.onEscapePressed: event => {
                    event.accepted = true;
                    authShell.handleEscape();
                }

                Behavior on color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: Theme.animFast }
                }
                Behavior on scale {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 180; easing.type: Easing.OutBack }
                }
            }

            // Dropdown de identidades (borderless, solo visible al desplegar o animar)
            Item {
                id: identityListContainer
                Layout.fillWidth: true
                Layout.preferredHeight: 0
                clip: true
                visible: polkitAgent.flow !== null && polkitAgent.flow.identities.length > 1 && (polkitRoot.identityMenuOpen || height > 0)
                opacity: polkitRoot.identityMenuOpen ? 1 : 0

                Rectangle {
                    id: identityListSurface
                    anchors.left: parent.left
                    anchors.right: parent.right
                    height: identityListCol.implicitHeight + 8
                    radius: Theme.radiusMd
                    color: Theme.surfaceInput

                    ColumnLayout {
                        id: identityListCol
                        anchors {
                            top: parent.top
                            left: parent.left
                            right: parent.right
                            margins: 4
                        }
                        spacing: 2

                        Repeater {
                            model: polkitAgent.flow ? polkitAgent.flow.identities : []

                            delegate: Rectangle {
                                required property var modelData
                                required property int index
                                readonly property bool isCurrent: polkitAgent.flow !== null && polkitAgent.flow.selectedIdentity === modelData

                                Layout.fillWidth: true
                                implicitHeight: 32
                                radius: Theme.radiusSm
                                color: isCurrent
                                    ? Theme.tint(Theme.accent, 0.16)
                                    : (idItemHov.hovered ? Theme.tint(Theme.text, Theme.ghostHover) : "transparent")

                                HoverHandler { id: idItemHov }

                                RowLayout {
                                    spacing: 8
                                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }

                                    Text {
                                        text: modelData.displayName
                                        color: isCurrent ? Theme.readableOn(Theme.accent, Theme.surfaceInput, 4.5) : Theme.text
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        font {
                                            pixelSize: Theme.fontSizeBody
                                            bold: isCurrent
                                            family: Theme.fontFamily
                                        }
                                    }

                                    QsIcon {
                                        visible: isCurrent
                                        width: 14
                                        height: 14
                                        source: Theme.iconsPath + "check.svg"
                                        color: Theme.readableOn(Theme.accent, Theme.surfaceInput, 4.5)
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
                                    ColorAnimation { duration: Theme.animFast }
                                }
                            }
                        }
                    }
                }

                Behavior on Layout.preferredHeight {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 200; easing.type: Easing.OutCubic }
                }

                states: State {
                    name: "open"
                    when: polkitRoot.identityMenuOpen
                    PropertyChanges {
                        target: identityListContainer
                        Layout.preferredHeight: identityListSurface.height
                    }
                }

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 120 }
                }
            }

            // Mensaje suplementario de error o estado
            Rectangle {
                id: suppBox
                readonly property bool isErr: polkitAgent.flow !== null && polkitAgent.flow.supplementaryIsError
                visible: polkitAgent.flow !== null && polkitAgent.flow.supplementaryMessage !== ""
                Layout.fillWidth: true
                implicitHeight: suppRow.implicitHeight + 14
                radius: Theme.radiusMd
                color: suppBox.isErr ? Theme.tint(Theme.danger, 0.12) : Theme.tint(Theme.text, 0.05)

                RowLayout {
                    id: suppRow
                    anchors {
                        fill: parent
                        leftMargin: 12
                        rightMargin: 12
                        topMargin: 7
                        bottomMargin: 7
                    }
                    spacing: 8

                    QsIcon {
                        Layout.alignment: Qt.AlignTop
                        Layout.topMargin: 1
                        width: 14
                        height: 14
                        source: Theme.iconsPath + (suppBox.isErr ? "alert.svg" : "info.svg")
                        color: suppBox.isErr
                            ? Theme.readableOn(Theme.danger, Theme.surfaceCard, 4.5)
                            : Theme.muted
                    }

                    Text {
                        text: polkitAgent.flow ? polkitAgent.flow.supplementaryMessage : ""
                        color: suppBox.isErr
                            ? Theme.readableOn(Theme.danger, Theme.surfaceCard, 4.5)
                            : Theme.muted
                        wrapMode: Text.WordWrap
                        Layout.fillWidth: true
                        font { pixelSize: Theme.fontSizeBody; family: Theme.fontFamily }
                    }
                }
            }
        }
    }
}
