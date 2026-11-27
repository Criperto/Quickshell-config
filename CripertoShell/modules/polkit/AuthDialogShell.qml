import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import CripertoShell 1.0

PanelWindow {
    id: shellWin

    property string namespaceName: "qs-auth"
    property string titleText: ""
    property bool elideTitle: false
    property string placeholderText: I18n.t("common.auth.password_placeholder")
    property string failurePlaceholderText: I18n.t("common.auth.password_wrong")
    property bool showFailureText: false
    property bool responseVisible: false
    property bool acceptSucceeded: false
    property bool clearOnSubmit: true

    property alias passwordText: passwordInput.text
    default property alias bodyContent: bodySlot.data
    property alias headerExtra: headerExtraSlot.data

    signal submitted(string password)
    signal cancelled()
    signal passwordEdited()

    function resetAndFocus() {
        passwordInput.text = "";
        focusTimer.start();
        Qt.callLater(function() {
            passwordInput.forceActiveFocus();
        });
    }

    function stopFocusTimer() {
        focusTimer.stop();
    }

    function clearPassword() {
        passwordInput.text = "";
    }

    function triggerShake() {
        shakeAnim.start();
    }

    function triggerAcceptFlash() {}

    visible: false
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: namespaceName
    exclusionMode: ExclusionMode.Ignore
    color: "#60000000"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // Reclama foco continuamente mientras el diálogo está activo
    Timer {
        id: focusTimer
        interval: 100
        repeat: true
        running: false
        onTriggered: passwordInput.forceActiveFocus()
    }

    onVisibleChanged: {
        if (!visible) focusTimer.stop();
    }

    // Absorbe clicks en el fondo para no propagar ni cerrar (seguridad de auth)
    MouseArea {
        anchors.fill: parent
        z: -1
    }

    Item {
        id: dialogCard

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
            radius: Theme.radiusLg
            color: GamemodeService.gamemodeActive
                ? Theme.elevatedSurface(Theme.surface, 0.06, -0.04, 1.0)
                : Theme.surfaceRaised
            border.width: 1
            border.color: Theme.borderDefault
            layer.enabled: shellWin.visible && !GamemodeService.gamemodeActive

            layer.effect: MultiEffect {
                shadowEnabled: !GamemodeService.gamemodeActive
                shadowColor: "#D0000000"
                shadowBlur: 0.8
                shadowVerticalOffset: 12
                shadowHorizontalOffset: 0
            }

            MouseArea {
                id: globalMouseTracker
                anchors.fill: parent
                hoverEnabled: true
                propagateComposedEvents: true
                acceptedButtons: Qt.NoButton
            }

            Rectangle {
                z: -1
                width: 320
                height: 320
                radius: 160
                x: globalMouseTracker.mouseX - 160
                y: globalMouseTracker.mouseY - 160
                color: Theme.tint(Theme.accent, 0.04)
                opacity: globalMouseTracker.containsMouse ? 1 : 0

                Behavior on opacity {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    NumberAnimation { duration: 300 }
                }

                layer.enabled: shellWin.visible && HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                layer.effect: MultiEffect {
                    blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                    blurMax: HyprlandConfig.quickshellBlurMax
                    blur: 0.9
                }
            }
        }

        SequentialAnimation {
            id: shakeAnim
            NumberAnimation { target: cardShakeTx; property: "x"; to: -12; duration: 50; easing.type: Easing.OutQuad }
            NumberAnimation { target: cardShakeTx; property: "x"; to: 12; duration: 50; easing.type: Easing.InOutQuad }
            NumberAnimation { target: cardShakeTx; property: "x"; to: -10; duration: 50; easing.type: Easing.InOutQuad }
            NumberAnimation { target: cardShakeTx; property: "x"; to: 10; duration: 50; easing.type: Easing.InOutQuad }
            NumberAnimation { target: cardShakeTx; property: "x"; to: -5; duration: 40; easing.type: Easing.InOutQuad }
            NumberAnimation { target: cardShakeTx; property: "x"; to: 0; duration: 40; easing.type: Easing.InQuad }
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

            // Encabezado: ícono + título + slot derecho (selector identidad o pill usuario)
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Image {
                    width: 32
                    height: 32
                    source: Theme.iconsPath + "shield-lock.svg"
                    sourceSize: Qt.size(32, 32)
                    Layout.alignment: Qt.AlignTop
                    layer.enabled: visible
                    layer.effect: MultiEffect {
                        colorization: 1
                        colorizationColor: Theme.accent
                    }
                }

                Text {
                    text: shellWin.titleText
                    color: Theme.text
                    elide: shellWin.elideTitle ? Text.ElideRight : Text.ElideNone
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    font {
                        pixelSize: Theme.fontSizeTitleLarge
                        bold: true
                        family: Theme.fontFamily
                    }
                }

                RowLayout {
                    id: headerExtraSlot
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 6
                }
            }

            // Slot central opcional (dropdown de identidades, mensaje de flow, etc.)
            ColumnLayout {
                id: bodySlot
                Layout.fillWidth: true
                spacing: 12
                visible: children.length > 0
            }

            // Campo de contraseña (estilo LockSurface)
            Rectangle {
                id: passwordPill
                Layout.fillWidth: true
                implicitHeight: 42
                radius: Theme.radiusPill
                color: Theme.surfaceInput
                border.width: 1
                border.color: passwordInput.activeFocus ? Theme.borderFocus : Theme.borderSubtle
                clip: true

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    visible: passwordInput.text === ""
                    text: shellWin.showFailureText ? shellWin.failurePlaceholderText : shellWin.placeholderText
                    color: shellWin.showFailureText ? Theme.danger : Theme.muted
                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeTitle }

                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 150 }
                    }
                }

                TextInput {
                    id: passwordInput

                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    echoMode: shellWin.responseVisible ? TextInput.Normal : TextInput.Password
                    opacity: 0
                    color: Theme.text
                    focus: true
                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeTitle }

                    CustomTextCursor {}

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton) {
                                sharedContextMenu.open(passwordInput);
                            }
                        }
                    }

                    onTextChanged: {
                        shellWin.passwordEdited();
                    }

                    onAccepted: {
                        if (text !== "") {
                            var submittedText = text;
                            if (shellWin.clearOnSubmit) text = "";
                            shellWin.submitted(submittedText);
                        }
                    }
                }

                QsPasswordDots {
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !shellWin.responseVisible && passwordInput.text.length > 0
                    length: passwordInput.text.length
                    errorState: shellWin.showFailureText
                }

                Text {
                    visible: shellWin.responseVisible && passwordInput.text.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    text: passwordInput.text
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: Theme.fontSizeTitle }
                }
            }

            // Botones: Cancelar + Aceptar
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                QsButton {
                    id: btnCancel
                    variant: "secondary"
                    Layout.fillWidth: true
                    implicitHeight: 36
                    text: I18n.t("common.actions.cancel")
                    onClicked: shellWin.cancelled()
                }

                QsButton {
                    id: btnAccept
                    variant: "primary"
                    Layout.fillWidth: true
                    implicitHeight: 36
                    enabled: passwordInput.text.length > 0 || shellWin.acceptSucceeded
                    text: shellWin.acceptSucceeded ? "✓" : I18n.t("common.actions.accept")
                    onClicked: {
                        if (passwordInput.text !== "") {
                            var submittedText = passwordInput.text;
                            if (shellWin.clearOnSubmit) passwordInput.text = "";
                            shellWin.submitted(submittedText);
                        }
                    }

                    Binding {
                        target: btnAccept
                        property: "color"
                        value: Theme.tint(Theme.success, 0.7)
                        when: shellWin.acceptSucceeded
                        restoreMode: Binding.RestoreBindingOrValue
                    }
                }
            }

            Item { implicitHeight: 2 }
        }

        transform: Translate {
            id: cardShakeTx
            x: 0
        }
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
