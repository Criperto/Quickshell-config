import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import CripertoShell 1.0

PanelWindow {
    id: shellWin

    property string namespaceName: "qs-auth"
    property string iconSource: Theme.iconsPath + "shield-lock.svg"
    property string titleText: ""
    property string subtitleText: ""
    property bool elideTitle: false
    property string placeholderText: I18n.t("common.auth.password_placeholder")
    property string failurePlaceholderText: I18n.t("common.auth.password_wrong")
    property bool showFailureText: false
    property bool responseVisible: false
    property bool acceptSucceeded: false
    property bool clearOnSubmit: true
    property bool interceptEscape: false

    property bool _revealPassword: false
    property int _focusAttempts: 0
    property real _enterOpacity: 0.0
    property real _enterScale: 0.96
    property ShellScreen targetScreen: HyprlandEvents.resolveFocusedScreen()

    property alias passwordText: passwordInput.text
    default property alias bodyContent: bodySlot.data
    property alias headerExtra: headerExtraSlot.data
    readonly property alias stageItem: stage

    signal submitted(string password)
    signal cancelled()
    signal passwordEdited()
    signal escapeIntercepted()

    function resetAndFocus() {
        targetScreen = HyprlandEvents.resolveFocusedScreen();
        passwordInput.text = "";
        _revealPassword = false;
        _focusAttempts = 0;
        focusTimer.restart();
        Qt.callLater(function() {
            if (passwordInput) {
                passwordInput.forceActiveFocus();
            }
        });
    }

    function stopFocusTimer() {
        focusTimer.stop();
    }

    function clearPassword() {
        passwordInput.text = "";
    }

    function triggerShake() {
        if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
            shakeAnim.start();
        }
    }

    function triggerAcceptFlash() {}

    function handleEscape() {
        if (shellWin.interceptEscape) {
            shellWin.escapeIntercepted();
            return;
        }
        shellWin.cancelled();
    }

    function _playEnterAnim() {
        if (Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
            _enterOpacity = 0.0;
            _enterScale = 0.96;
            Qt.callLater(function() {
                if (shellWin && shellWin.visible) {
                    _enterOpacity = 1.0;
                    _enterScale = 1.0;
                }
            });
        } else {
            _enterOpacity = 1.0;
            _enterScale = 1.0;
        }
    }

    screen: targetScreen ?? HyprlandEvents.resolveFocusedScreen()
    visible: false
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: namespaceName
    exclusionMode: ExclusionMode.Ignore
    color: GamemodeService.gamemodeActive ? "#88000000" : "#66000000"

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // Reintenta foco al abrir la superficie Wayland sin robar foco indefinidamente al navegar con Tab
    Timer {
        id: focusTimer
        interval: 50
        repeat: true
        running: false
        onTriggered: {
            if (!shellWin.visible) {
                stop();
                return;
            }
            shellWin._focusAttempts++;
            if (passwordInput.activeFocus || shellWin._focusAttempts >= 10) {
                stop();
                return;
            }
            passwordInput.forceActiveFocus();
        }
    }

    onVisibleChanged: {
        if (visible) {
            resetAndFocus();
            _playEnterAnim();
        } else {
            focusTimer.stop();
            _revealPassword = false;
            _enterOpacity = 0.0;
            _enterScale = 0.96;
        }
    }

    Component.onCompleted: {
        if (visible) {
            resetAndFocus();
            _playEnterAnim();
        }
    }

    Item {
        id: stage
        anchors.fill: parent
        focus: true

        Keys.onEscapePressed: event => {
            event.accepted = true;
            shellWin.handleEscape();
        }

        // Absorbe clicks en el fondo para no propagar ni cerrar (seguridad de auth)
        MouseArea {
            anchors.fill: parent
            z: -1
        }

        Item {
            id: dialogCard

        readonly property int cardRadius: Math.max(12, Math.min(20, HyprlandConfig.rounding > 0 ? HyprlandConfig.rounding : Theme.radiusLg))
        readonly property color cardSurface: GamemodeService.gamemodeActive
            ? Theme.elevatedSurface(Theme.surface, 0.06, -0.04, 1.0)
            : Theme.elevatedSurface(Theme.surface, 0.06, -0.04, Math.max(0.92, Theme.panelOpacity))

        width: Math.min(460, Math.round(parent.width * 0.9))
        height: Math.min(contentCol.implicitHeight + 40, Math.round(parent.height * 0.9))
        x: Math.round((parent.width - width) / 2)
        y: Math.round((parent.height - height) / 2)
        opacity: shellWin._enterOpacity
        scale: shellWin._enterScale

        Behavior on opacity {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }

        Behavior on scale {
            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }

        Keys.onEscapePressed: event => {
            event.accepted = true;
            shellWin.handleEscape();
        }

        MouseArea {
            anchors.fill: parent
            z: -1
        }

        // Superficie aislada sin hijos desbordantes para garantizar sombra limpia sin halos
        Rectangle {
            id: cardBg
            anchors.fill: parent
            radius: dialogCard.cardRadius
            color: dialogCard.cardSurface
            border.width: 1
            border.color: Theme.borderDefault
            layer.enabled: shellWin.visible && !GamemodeService.gamemodeActive

            layer.effect: MultiEffect {
                shadowEnabled: !GamemodeService.gamemodeActive
                shadowColor: "#90000000"
                shadowBlur: 0.75
                shadowVerticalOffset: 8
                shadowHorizontalOffset: 0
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
                margins: 20
            }

            // Encabezado: chip de ícono + título/subtítulo + slot derecho (identidad o usuario)
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    Layout.alignment: Qt.AlignTop
                    implicitWidth: 38
                    implicitHeight: 38
                    width: 38
                    height: 38
                    radius: Theme.radiusMd
                    color: shellWin.acceptSucceeded
                        ? Theme.tint(Theme.success, 0.16)
                        : (shellWin.showFailureText ? Theme.tint(Theme.danger, 0.16) : Theme.tint(Theme.accent, 0.14))

                    Behavior on color {
                        enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                        ColorAnimation { duration: Theme.animFast }
                    }

                    QsIcon {
                        anchors.centerIn: parent
                        width: 20
                        height: 20
                        source: shellWin.acceptSucceeded ? (Theme.iconsPath + "check.svg") : shellWin.iconSource
                        color: shellWin.acceptSucceeded
                            ? Theme.readableOn(Theme.success, dialogCard.cardSurface, 4.5)
                            : (shellWin.showFailureText
                                ? Theme.readableOn(Theme.danger, dialogCard.cardSurface, 4.5)
                                : Theme.readableOn(Theme.accent, dialogCard.cardSurface, 4.5))
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 2

                    Text {
                        text: shellWin.titleText
                        color: Theme.text
                        elide: shellWin.elideTitle ? Text.ElideRight : Text.ElideNone
                        wrapMode: shellWin.elideTitle ? Text.NoWrap : Text.WordWrap
                        Layout.fillWidth: true
                        font {
                            pixelSize: Theme.fontSizeTitleLarge
                            bold: true
                            family: Theme.fontFamilyDisplay
                        }
                    }

                    Text {
                        visible: shellWin.subtitleText !== ""
                        text: shellWin.subtitleText
                        color: Theme.muted
                        wrapMode: Text.WordWrap
                        maximumLineCount: 4
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        font {
                            pixelSize: Theme.fontSizeBody
                            family: Theme.fontFamily
                        }
                    }
                }

                RowLayout {
                    id: headerExtraSlot
                    Layout.alignment: Qt.AlignTop
                    spacing: 6
                }
            }

            // Slot central opcional (selector de identidades o mensajes suplementarios)
            ColumnLayout {
                id: bodySlot
                Layout.fillWidth: true
                spacing: 10
                visible: {
                    for (var i = 0; i < children.length; i++) {
                        if (children[i].visible && (children[i].implicitHeight > 0 || children[i].height > 0)) {
                            return true;
                        }
                    }
                    return false;
                }
            }

            // Campo de contraseña limpio sin borde
            Rectangle {
                id: passwordField
                Layout.fillWidth: true
                implicitHeight: 44
                radius: Theme.radiusMd
                color: shellWin.showFailureText
                    ? Theme.tint(Theme.danger, 0.14)
                    : (passwordInput.activeFocus
                        ? Theme.elevatedSurface(Theme.surface, -0.07, -0.08, 0.90)
                        : Theme.surfaceInput)
                clip: true

                Behavior on color {
                    enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    ColorAnimation { duration: Theme.animFast }
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    cursorShape: Qt.IBeamCursor
                    onPressed: mouse => {
                        passwordInput.forceActiveFocus();
                        mouse.accepted = true;
                    }
                }

                RowLayout {
                    anchors {
                        fill: parent
                        leftMargin: 14
                        rightMargin: shellWin.responseVisible ? 14 : 8
                    }
                    spacing: 8

                    Item {
                        id: inputViewport
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true

                        Text {
                            anchors {
                                left: parent.left
                                right: parent.right
                                verticalCenter: parent.verticalCenter
                            }
                            visible: passwordInput.text === ""
                            text: shellWin.showFailureText ? shellWin.failurePlaceholderText : shellWin.placeholderText
                            color: shellWin.showFailureText
                                ? Theme.readableOn(Theme.danger, dialogCard.cardSurface, 4.5)
                                : Theme.muted
                            elide: Text.ElideRight
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeTitle }

                            Behavior on color {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                                ColorAnimation { duration: 150 }
                            }
                        }

                        TextInput {
                            id: passwordInput
                            anchors.fill: parent
                            verticalAlignment: TextInput.AlignVCenter
                            echoMode: (shellWin.responseVisible || shellWin._revealPassword)
                                ? TextInput.Normal
                                : TextInput.Password
                            opacity: (shellWin.responseVisible || shellWin._revealPassword) ? 1 : 0
                            color: Theme.text
                            cursorVisible: false
                            selectByMouse: false
                            focus: true
                            clip: true
                            inputMethodHints: shellWin.responseVisible
                                ? Qt.ImhNone
                                : (Qt.ImhSensitiveData | Qt.ImhNoPredictiveText | Qt.ImhNoAutoUppercase)
                            font { family: Theme.fontFamily; pixelSize: Theme.fontSizeTitle }

                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.RightButton | Qt.MiddleButton
                                cursorShape: Qt.IBeamCursor
                                onPressed: mouse => {
                                    mouse.accepted = true;
                                    passwordInput.forceActiveFocus();
                                }
                            }

                            Keys.onPressed: event => {
                                var ctrl = (event.modifiers & Qt.ControlModifier) !== 0;
                                var shift = (event.modifiers & Qt.ShiftModifier) !== 0;
                                if (event.matches(StandardKey.Copy)
                                    || event.matches(StandardKey.Cut)
                                    || event.matches(StandardKey.Paste)
                                    || event.key === Qt.Key_Copy
                                    || event.key === Qt.Key_Cut
                                    || event.key === Qt.Key_Paste
                                    || (ctrl && (event.key === Qt.Key_C || event.key === Qt.Key_V || event.key === Qt.Key_X || event.key === Qt.Key_Insert))
                                    || (shift && (event.key === Qt.Key_Insert || event.key === Qt.Key_Delete))) {
                                    event.accepted = true;
                                    return;
                                }
                            }

                            Keys.onEscapePressed: event => {
                                event.accepted = true;
                                shellWin.handleEscape();
                            }

                            onTextChanged: shellWin.passwordEdited()

                            onAccepted: {
                                if (text !== "") {
                                    var submittedText = text;
                                    if (shellWin.clearOnSubmit) text = "";
                                    shellWin._revealPassword = false;
                                    shellWin.submitted(submittedText);
                                }
                            }
                        }

                        Item {
                            id: dotsViewport
                            anchors {
                                left: parent.left
                                right: parent.right
                                verticalCenter: parent.verticalCenter
                            }
                            height: 12
                            clip: true
                            visible: !shellWin.responseVisible && !shellWin._revealPassword && passwordInput.text.length > 0

                            QsPasswordDots {
                                anchors.verticalCenter: parent.verticalCenter
                                x: Math.min(0, dotsViewport.width - implicitWidth)
                                dotSize: 10
                                spacing: 4
                                length: passwordInput.text.length
                                errorState: shellWin.showFailureText
                            }
                        }
                    }

                    // Toggle para mostrar/ocultar la contraseña escrita
                    Rectangle {
                        id: revealBtn
                        visible: !shellWin.responseVisible
                        Layout.alignment: Qt.AlignVCenter
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        width: 30
                        height: 30
                        radius: Theme.radiusSm
                        activeFocusOnTab: true
                        color: revealMa.pressed
                            ? Theme.tint(Theme.text, Theme.ghostPress)
                            : (revealHov.hovered ? Theme.tint(Theme.text, Theme.ghostHover) : "transparent")

                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive
                            ColorAnimation { duration: Theme.animFast }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: parent.radius
                            color: "transparent"
                            border.width: 1.5
                            border.color: Theme.borderFocus
                            visible: revealBtn.activeFocus
                        }

                        QsIcon {
                            anchors.centerIn: parent
                            width: 16
                            height: 16
                            source: Theme.iconsPath + (shellWin._revealPassword ? "visibility-off.svg" : "visibility.svg")
                            color: (revealHov.hovered || shellWin._revealPassword) ? Theme.text : Theme.muted
                        }

                        HoverHandler { id: revealHov }

                        MouseArea {
                            id: revealMa
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                shellWin._revealPassword = !shellWin._revealPassword;
                                passwordInput.forceActiveFocus();
                            }
                        }

                        Keys.onReturnPressed: event => {
                            event.accepted = true;
                            shellWin._revealPassword = !shellWin._revealPassword;
                        }
                        Keys.onSpacePressed: event => {
                            event.accepted = true;
                            shellWin._revealPassword = !shellWin._revealPassword;
                        }
                        Keys.onEscapePressed: event => {
                            event.accepted = true;
                            shellWin.handleEscape();
                        }
                    }
                }
            }

            // Botones: Cancelar + Aceptar
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                QsButton {
                    id: btnCancel
                    variant: "secondary"
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: 38
                    text: I18n.t("common.actions.cancel")
                    onClicked: shellWin.cancelled()
                    Keys.onEscapePressed: event => {
                        event.accepted = true;
                        shellWin.handleEscape();
                    }
                }

                QsButton {
                    id: btnAccept
                    variant: "primary"
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    implicitHeight: 38
                    enabled: passwordInput.text.length > 0 || shellWin.acceptSucceeded
                    text: shellWin.acceptSucceeded ? "" : I18n.t("common.actions.accept")
                    onClicked: {
                        if (passwordInput.text !== "") {
                            var submittedText = passwordInput.text;
                            if (shellWin.clearOnSubmit) passwordInput.text = "";
                            shellWin._revealPassword = false;
                            shellWin.submitted(submittedText);
                        }
                    }
                    Keys.onEscapePressed: event => {
                        event.accepted = true;
                        shellWin.handleEscape();
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: btnAccept.radius
                        color: Theme.success
                        visible: shellWin.acceptSucceeded

                        QsIcon {
                            anchors.centerIn: parent
                            width: 18
                            height: 18
                            source: Theme.iconsPath + "check.svg"
                            color: Theme.textOn(Theme.success)
                        }
                    }
                }
            }
        }

        transform: Translate {
            id: cardShakeTx
            x: 0
        }
    }
    }
}
