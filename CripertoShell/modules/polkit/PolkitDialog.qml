// ─────────────────────────────────────────────────────────────────────────────
// PolkitDialog.qml — Agente de autenticación Polkit nativo
// Embebido en el shell principal (siempre registrado como agente).
// Se muestra cuando una aplicación solicita autenticación privilegiada.
// Colores reactivos vía Theme singleton (sin reinicio al cambiar wallpaper).

// Input de contraseña: basado en LockSurface.qml (puntos animados).
// Chevron del selector: basado en MainPanel.qml (rotación animada).
// Ventana: patrón mixer/bluetooth/emoji (Overlay, Exclusive, card centrada)
//   pero sin cierre al clickear fuera (seguridad).
// ─────────────────────────────────────────────────────────────────────────────

import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Polkit
import Quickshell.Wayland
import Quickshell.Widgets
import CripertoShell 1.0

// Se instancia una sola vez en shell.qml como: PolkitDialog {}
// No necesita lock file — siempre está activo dentro del shell principal.
Item {
    id: polkitRoot

    // ── Estado visual ─────────────────────────────────────────────────────────
    property bool identityMenuOpen: false
    property bool showFailureText: false

    // ── Agente Polkit nativo de Quickshell ────────────────────────────────────
    PolkitAgent {
        // path por defecto: /org/quickshell/Polkit

        id: polkitAgent

        onAuthenticationRequestStarted: {
            // Reset del estado visual al empezar un nuevo request
            passwordInput.text = "";
            identityMenuOpen = false;
            polkitWin.visible = true;
            focusTimer.start();
            Qt.callLater(function() {
                passwordInput.forceActiveFocus();
            });
        }
        onFlowChanged: {
            // Si el flow se destruye (terminó la autenticación con éxito o cancelación), cerramos la ventana
            if (flow === null) {
                polkitWin.visible = false;
                focusTimer.stop();
            }
        }
    }

    // Timer para ocultar "Contraseña incorrecta" del placeholder
    Timer {
        id: failureTimer

        interval: 2500
        repeat: false
        onTriggered: polkitRoot.showFailureText = false
    }

    // Reclama el foco continuamente mientras polkit está activo,
    // evitando que otras ventanas de quickshell se lo roben.
    Timer {
        id: focusTimer

        interval: 100
        repeat: true
        running: false
        onTriggered: passwordInput.forceActiveFocus()
    }

    // Conexión al flow para manejar resultado
    Connections {
        function onAuthenticationSucceeded() {
            successTimer.start();
        }

        function onAuthenticationFailed() {
            shakeAnim.start();
            polkitRoot.showFailureText = true;
            failureTimer.restart();
        }

        function onAuthenticationRequestCancelled() {
            polkitWin.visible = false;
        }

        target: polkitAgent.flow
        enabled: polkitAgent.flow !== null
    }

    // Timer para cerrar con delay tras éxito (brief feedback visual)
    Timer {
        id: successTimer

        interval: 600
        repeat: false
        onTriggered: polkitWin.visible = false
    }

    // ── Ventana ───────────────────────────────────────────────────────────────
    PanelWindow {
        // ❌ NO hay MouseArea de cierre en el fondo (es seguridad)
        // ❌ NO hay Shortcut Escape que cierre

        id: polkitWin

        visible: false
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        WlrLayershell.namespace: "qs-polkit"
        exclusionMode: ExclusionMode.Ignore
        // Fondo dimming oscuro (modal) — NO transparente como mixer/bt/emoji
        color: "#60000000"

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        // Absorbe clicks en el fondo para que no se propaguen
        MouseArea {
            // No hace nada — solo absorbe

            anchors.fill: parent
            z: -1
        }

        // ── Card centrada ─────────────────────────────────────────────────────
        Item {
            id: polkitCard

            width: Math.min(480, parent.width * 0.9)
            height: contentCol.implicitHeight + 32
            x: (parent.width - width) / 2
            y: (parent.height - height) / 2

            // Absorbe clicks dentro del card
            MouseArea {
                anchors.fill: parent
                z: -1
            }

            // Fondo del card
            Rectangle {
                anchors.fill: parent
                radius: 16
                color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.05), GamemodeService.gamemodeActive ? 1.0 : 0.90)
                layer.enabled: polkitWin.visible && !GamemodeService.gamemodeActive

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
                    layer.enabled: polkitWin.visible && !GamemodeService.gamemodeActive
                    layer.effect: MultiEffect {
                        blurEnabled: true
                        blur: 0.9
                    }
                }
            }

            SequentialAnimation {
                id: shakeAnim

                NumberAnimation {
                    target: cardShakeTx
                    property: "x"
                    to: -12
                    duration: 50
                    easing.type: Easing.OutQuad
                }

                NumberAnimation {
                    target: cardShakeTx
                    property: "x"
                    to: 12
                    duration: 50
                    easing.type: Easing.InOutQuad
                }

                NumberAnimation {
                    target: cardShakeTx
                    property: "x"
                    to: -10
                    duration: 50
                    easing.type: Easing.InOutQuad
                }

                NumberAnimation {
                    target: cardShakeTx
                    property: "x"
                    to: 10
                    duration: 50
                    easing.type: Easing.InOutQuad
                }

                NumberAnimation {
                    target: cardShakeTx
                    property: "x"
                    to: -5
                    duration: 40
                    easing.type: Easing.InOutQuad
                }

                NumberAnimation {
                    target: cardShakeTx
                    property: "x"
                    to: 0
                    duration: 40
                    easing.type: Easing.InQuad
                }

            }

            // ── Contenido ─────────────────────────────────────────────────────
            ColumnLayout {
                id: contentCol

                spacing: 16

                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                    margins: 16
                }

                // ── Encabezado: ícono + título + selector de identidad ─────────
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    // Ícono shield-lock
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

                    // Título
                    Text {
                        text: I18n.t("common.auth.required")
                        color: Theme.text
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter

                        font {
                            pixelSize: 16
                            bold: true
                            family: Theme.fontFamily
                        }

                    }

                    // ── Selector de identidad (chevron animado) ───────────────
                    // Solo visible si hay más de 1 identidad
                    Rectangle {
                        visible: polkitAgent.flow !== null && polkitAgent.flow.identities.length > 1
                        Layout.alignment: Qt.AlignVCenter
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

                        HoverHandler {
                            id: identityHov
                        }

                        RowLayout {
                            id: identityRow

                            anchors.centerIn: parent
                            spacing: 4

                            Text {
                                text: polkitAgent.flow ? (polkitAgent.flow.selectedIdentity ? polkitAgent.flow.selectedIdentity.displayName : "") : ""
                                color: identityHov.containsMouse ? Theme.text : Theme.muted
                                elide: Text.ElideRight
                                Layout.maximumWidth: 120

                                font {
                                    pixelSize: 12
                                    family: Theme.fontFamily
                                }
                            }

                            // Chevron con rotación animada (patrón MainPanel trayBtn)
                            Image {
                                id: identityChevron

                                property real identityChevronAngle: 0

                                width: 14
                                height: 14
                                source: Theme.iconsPath + "chevron-down.svg"
                                sourceSize: Qt.size(14, 14)
                                rotation: identityChevronAngle
                                layer.enabled: true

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
                            onClicked: {
                                polkitRoot.identityMenuOpen = !polkitRoot.identityMenuOpen;
                            }
                        }

                        Behavior on color {
                            enabled: Theme.animationsEnabled

                            ColorAnimation {
                                duration: 100
                            }
                        }

                        Behavior on border.color {
                            enabled: Theme.animationsEnabled

                            ColorAnimation {
                                duration: 100
                            }
                        }

                        Behavior on scale {
                            enabled: Theme.animationsEnabled

                            NumberAnimation {
                                duration: 200
                                easing.type: Easing.OutBack
                            }
                        }
                    }

                }

                // ── Animaciones del chevron (patrón MainPanel) ─────────────────
                // Separadas para que no se pierda la rotación en cambios rápidos
                NumberAnimation {
                    id: chevronOpenAnim

                    target: identityChevron
                    property: "identityChevronAngle"
                    from: 0
                    to: 180
                    duration: 220
                    easing.type: Easing.InOutQuad
                }

                NumberAnimation {
                    id: chevronCloseAnim

                    target: identityChevron
                    property: "identityChevronAngle"
                    from: 180
                    to: 360
                    duration: 220
                    easing.type: Easing.InOutQuad
                    onFinished: identityChevron.identityChevronAngle = 0
                }

                Connections {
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

                    target: polkitRoot
                }

                // ── Dropdown de identidades (animado) ─────────────────────────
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
                                color: isCurrent ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18) : idItemHov.containsMouse ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07) : "transparent"

                                HoverHandler {
                                    id: idItemHov
                                }

                                RowLayout {
                                    spacing: 8

                                    anchors {
                                        fill: parent
                                        leftMargin: 10
                                        rightMargin: 8
                                    }

                                    Rectangle {
                                        width: 6
                                        height: 6
                                        radius: 3
                                        color: isCurrent ? Theme.accent : "transparent"
                                        border.color: isCurrent ? "transparent" : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.25)
                                        border.width: 1
                                    }

                                    Text {
                                        text: modelData.displayName
                                        color: isCurrent ? Theme.accent : Theme.text
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight

                                        font {
                                            pixelSize: 12
                                            bold: isCurrent
                                            family: Theme.fontFamily
                                        }

                                    }

                                }

                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (!isCurrent && polkitAgent.flow) {
                                            polkitAgent.flow.selectedIdentity = modelData;
                                            passwordInput.text = "";
                                        }
                                        polkitRoot.identityMenuOpen = false;
                                    }
                                }

                                Behavior on color {
                                    enabled: Theme.animationsEnabled

                                    ColorAnimation {
                                        duration: 100
                                    }

                                }

                            }

                        }

                    }

                    Behavior on Layout.preferredHeight {
                        enabled: Theme.animationsEnabled

                        NumberAnimation {
                            duration: 220
                            easing.type: Easing.OutCubic
                        }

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
                        enabled: Theme.animationsEnabled

                        NumberAnimation {
                            duration: 120
                        }

                    }

                }

                // ── Mensaje del flow ──────────────────────────────────────────
                Text {
                    text: polkitAgent.flow ? polkitAgent.flow.message : ""
                    color: Theme.text
                    opacity: 0.85
                    wrapMode: Text.WordWrap
                    horizontalAlignment: Text.AlignHCenter
                    Layout.alignment: Qt.AlignHCenter
                    Layout.fillWidth: true

                    font {
                        pixelSize: 13
                        family: Theme.fontFamily
                    }

                }

                // ── Mensaje de error suplementario ────────────────────────────
                Text {
                    // rojo para errores

                    visible: polkitAgent.flow !== null && polkitAgent.flow.supplementaryMessage !== ""
                    text: polkitAgent.flow ? polkitAgent.flow.supplementaryMessage : ""
                    color: polkitAgent.flow && polkitAgent.flow.supplementaryIsError ? Qt.hsva(0, 0.8, 0.9, 1) : Theme.muted
                    wrapMode: Text.WordWrap
                    horizontalAlignment: Text.AlignHCenter
                    Layout.alignment: Qt.AlignHCenter
                    Layout.fillWidth: true

                    font {
                        pixelSize: 12
                        family: Theme.fontFamily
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

                    // Placeholder
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        visible: passwordInput.text === ""
                        text: polkitRoot.showFailureText ? I18n.t("common.auth.password_wrong") : I18n.t("common.auth.password_placeholder")
                        color: polkitRoot.showFailureText ? Qt.hsva(0, 0.8, 0.9, 1) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.35)

                        font {
                            family: Theme.fontFamily
                            pixelSize: 14
                        }

                        Behavior on color {
                            enabled: Theme.animationsEnabled

                            ColorAnimation {
                                duration: 150
                            }

                        }

                    }

                    // TextInput invisible (opacity 0) — igual que LockSurface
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
                        id: passwordInput

                        property int prevLength: 0

                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                        selectedTextColor: Theme.text
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        anchors.right: parent.right
                        anchors.rightMargin: 16
                        echoMode: polkitAgent.flow && polkitAgent.flow.responseVisible ? TextInput.Normal : TextInput.Password
                        opacity: 0 // invisible — los dots muestran la contraseña
                        color: Theme.text
                        focus: true
                        onTextChanged: {
                            polkitRoot.showFailureText = false;
                            Qt.callLater(function() {
                                prevLength = text.length;
                            });
                        }
                        onAccepted: {
                            if (text !== "" && polkitAgent.flow) {
                                polkitAgent.flow.submit(text);
                                text = "";
                            }
                        }

                        font {
                            family: Theme.fontFamily
                            pixelSize: 14
                        }

                        cursorDelegate: Component {
                            Rectangle {
                                width: 3
                                radius: 1.5
                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                            }

                        }

                    }

                    // ── Puntos animados (estilo LockSurface) ──────────────────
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

                    // Texto visible si responseVisible es true
                    Text {
                        visible: polkitAgent.flow !== null && polkitAgent.flow.responseVisible && passwordInput.text.length > 0
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        anchors.leftMargin: 16
                        text: passwordInput.text
                        color: Theme.text

                        font {
                            family: Theme.fontFamily
                            pixelSize: 14
                        }

                    }

                }

                // ── Botones: Cancelar + Aceptar (Kitchen Sink V2 Spring Style) ─
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    // Cancelar (Secondary Spring Button - basando en primario con opacidad y saturación reducidas)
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
                            enabled: Theme.animationsEnabled
                            ColorAnimation { duration: 100 }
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
                            color: cancelHov.containsMouse ? Theme.text : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation * 0.3, Theme.text.hsvValue, 0.85)
                            font {
                                pixelSize: 13
                                bold: true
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
                            onClicked: {
                                if (polkitAgent.flow)
                                    polkitAgent.flow.cancelAuthenticationRequest();

                                polkitWin.visible = false;
                            }
                        }
                    }

                    // Aceptar (Primary Spring Button con Flash - kitchen-sink-v2)
                    Rectangle {
                        id: btnAccept
                        Layout.fillWidth: true
                        implicitHeight: 36
                        radius: 10
                        opacity: passwordInput.text.length > 0 ? 1.0 : 0.5
                        color: {
                            if (polkitAgent.flow && polkitAgent.flow.isCompleted && polkitAgent.flow.isSuccessful)
                                return Qt.hsva(Theme.success.hsvHue, Theme.success.hsvSaturation, Theme.success.hsvValue, 0.7);

                            return acceptMa.pressed
                                ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Math.min(1, Theme.accent.hsvValue + 0.15), 0.55)
                                : acceptHov.containsMouse
                                  ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.40)
                                  : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.24);
                        }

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
                            text: {
                                if (polkitAgent.flow && polkitAgent.flow.isCompleted && polkitAgent.flow.isSuccessful)
                                    return "✓";

                                return I18n.t("common.actions.accept");
                            }
                            color: (polkitAgent.flow && polkitAgent.flow.isCompleted && polkitAgent.flow.isSuccessful) ? Theme.text : Theme.accent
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
                                if (passwordInput.text !== "" && polkitAgent.flow) {
                                    animFlashAccept.restart();
                                    polkitAgent.flow.submit(passwordInput.text);
                                    passwordInput.text = "";
                                }
                            }
                        }
                    }
                }

                // Padding inferior
                Item {
                    implicitHeight: 2
                }

            }

            // Shake animation (error de contraseña)
            transform: Translate {
                id: cardShakeTx

                x: 0
            }

        }

    }

    ContextMenu {
        id: sharedContextMenu
    }
}
