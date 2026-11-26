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

    function triggerAcceptFlash() {
        animFlashAccept.restart();
    }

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
            radius: 16
            color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.05), GamemodeService.gamemodeActive ? 1.0 : 0.90)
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
                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.04)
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
                    layer.enabled: !GamemodeService.gamemodeActive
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
                        pixelSize: 16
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
                radius: 100
                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.1), 0.75)
                clip: true

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    visible: passwordInput.text === ""
                    text: shellWin.showFailureText ? shellWin.failurePlaceholderText : shellWin.placeholderText
                    color: shellWin.showFailureText ? Qt.hsva(0, 0.8, 0.9, 1) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)
                    font { family: Theme.fontFamily; pixelSize: 14 }

                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 150 }
                    }
                }

                TextInput {
                    id: passwordInput
                    property int prevLength: 0

                    selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                    selectedTextColor: Theme.text
                    cursorDelegate: CustomTextCursor {}
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    echoMode: shellWin.responseVisible ? TextInput.Normal : TextInput.Password
                    opacity: 0
                    color: Theme.text
                    focus: true
                    font { family: Theme.fontFamily; pixelSize: 14 }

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
                        Qt.callLater(function() {
                            prevLength = text.length;
                        });
                    }

                    onAccepted: {
                        if (text !== "") {
                            var submittedText = text;
                            if (shellWin.clearOnSubmit) text = "";
                            shellWin.submitted(submittedText);
                        }
                    }
                }

                // Puntos animados
                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3
                    visible: !shellWin.responseVisible && passwordInput.text.length > 0

                    Repeater {
                        model: passwordInput.text.length

                        delegate: Rectangle {
                            id: pwDot
                            required property int index
                            readonly property bool isNew: index === passwordInput.text.length - 1 && passwordInput.text.length > passwordInput.prevLength

                            width: 12
                            height: 12
                            radius: 6
                            color: Theme.text
                            scale: isNew ? 0 : 1
                            Component.onCompleted: {
                                if (isNew && Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
                                    pwDotAnim.start();
                                } else {
                                    scale = 1;
                                }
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

                Text {
                    visible: shellWin.responseVisible && passwordInput.text.length > 0
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    text: passwordInput.text
                    color: Theme.text
                    font { family: Theme.fontFamily; pixelSize: 14 }
                }
            }

            // Botones: Cancelar + Aceptar
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    id: btnCancel
                    Layout.fillWidth: true
                    implicitHeight: 36
                    radius: 10
                    color: cancelMa.pressed
                        ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation * 0.25, Math.min(1, Theme.accent.hsvValue + 0.10), 0.28)
                        : cancelHov.containsMouse
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation * 0.25, Theme.accent.hsvValue, 0.18)
                            : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation * 0.25, Theme.accent.hsvValue, 0.10)
                    scale: cancelMa.pressed ? 0.94 : 1.0

                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 100 }
                    }
                    Behavior on scale {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 200; easing.type: Easing.OutBack }
                    }

                    HoverHandler { id: cancelHov }

                    Text {
                        anchors.centerIn: parent
                        text: I18n.t("common.actions.cancel")
                        color: cancelHov.containsMouse ? Theme.text : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation * 0.3, Theme.text.hsvValue, 0.85)
                        font { pixelSize: 13; bold: true; family: Theme.fontFamily }

                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: 100 }
                        }
                    }

                    MouseArea {
                        id: cancelMa
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: shellWin.cancelled()
                    }
                }

                Rectangle {
                    id: btnAccept
                    Layout.fillWidth: true
                    implicitHeight: 36
                    radius: 10
                    opacity: passwordInput.text.length > 0 ? 1.0 : 0.5
                    color: {
                        if (shellWin.acceptSucceeded) {
                            return Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.7);
                        }
                        return acceptMa.pressed
                            ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.15), 0.55)
                            : acceptHov.containsMouse
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                                : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24);
                    }
                    scale: acceptMa.pressed ? 0.92 : 1.0

                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: 100 }
                    }
                    Behavior on opacity {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 100 }
                    }
                    Behavior on scale {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        NumberAnimation { duration: 250; easing.type: Easing.OutBack }
                    }

                    HoverHandler { id: acceptHov }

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
                        text: shellWin.acceptSucceeded ? "✓" : I18n.t("common.actions.accept")
                        color: shellWin.acceptSucceeded ? Theme.text : Theme.accent
                        font { pixelSize: 13; bold: true; family: Theme.fontFamily }
                    }

                    MouseArea {
                        id: acceptMa
                        anchors.fill: parent
                        cursorShape: passwordInput.text.length > 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: {
                            if (passwordInput.text !== "") {
                                animFlashAccept.restart();
                                var submittedText = passwordInput.text;
                                if (shellWin.clearOnSubmit) passwordInput.text = "";
                                shellWin.submitted(submittedText);
                            }
                        }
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
