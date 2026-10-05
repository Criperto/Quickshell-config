// UsersManager.qml — vista del módulo Usuarios para la Config App.
// Fase 1B: UI visual completa. Toda la lógica de sudo/Process la maneja el
// singleton UsersState (placeholders en esta fase).
// Secciones:
//   1. Header (título + subtítulo)
//   2. ListPanel (izquierda): botón "Añadir nuevo usuario" + ListView de users
//   3. EditPanel (derecha): avatar grande + form (gecos, username, tipo,
//      contraseña) + footer botones (Eliminar / Cancelar / Aplicar | Crear)

import "."

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import quickshell 1.0

Item {
    id: root

    // ── Estado local del form (resetea en _resetLocals) ──────────────────
    property string _localGecos: ""
    property string _localUsername: ""
    property bool _localIsAdmin: false
    property string _localPassword: ""
    property string _localPasswordConfirm: ""
    property bool _showPassword: false
    readonly property string _usernameRegex: "^[a-z_][a-z0-9_-]{0,31}$"
    readonly property bool _localUsernameValid: {
        var re = new RegExp(root._usernameRegex);
        return re.test(root._localUsername);
    }
    // ── Root mode: locked-by-default, solo expone el cambio de contraseña ──
    readonly property bool _isRoot: !UsersState.createMode && UsersState.selectedUsername === "root"
    readonly property bool _rootLocked: _isRoot && !UsersState.rootUnlocked
    // ── Dirty tracking ───────────────────────────────────────────────────
    readonly property bool dirty: {
        if (UsersState.createMode)
            return false;

        var su = UsersState.selectedUser;
        if (!su)
            return false;

        if (root._isRoot)
            return root._localPassword.length > 0 && root._passwordsMatch;

        if (root._localGecos !== su.gecos)
            return true;

        if (root._localIsAdmin !== su.isAdmin)
            return true;

        if (root._showPassword && root._localPassword.length > 0)
            return true;

        if (UsersState.pendingAvatarTempPath !== "")
            return true;

        return false;
    }
    readonly property bool _passwordsMatch: root._localPassword === root._localPasswordConfirm
    readonly property bool _passwordsFilled: root._localPassword.length > 0 && root._localPasswordConfirm.length > 0

    // ── Reset cuando cambia selección o modo ─────────────────────────────
    function _resetLocals() {
        if (UsersState.createMode) {
            root._localGecos = "";
            root._localUsername = "";
            root._localIsAdmin = false;
        } else {
            var su = UsersState.selectedUser;
            root._localGecos = su ? (su.gecos ?? "") : "";
            root._localUsername = su ? (su.username ?? "") : "";
            root._localIsAdmin = su ? (su.isAdmin ?? false) : false;
        }
        root._localPassword = "";
        root._localPasswordConfirm = "";
        // Descarta cualquier avatar pendiente (crop no aplicado)
        UsersState.pendingAvatarTempPath = "";
        // En modo creación o root unlocked, los campos de pwd están desplegados
        // de entrada (sin botón toggle).
        root._showPassword = UsersState.createMode || root._isRoot;
    }

    // ── Aplicar cambios en modo edición ──────────────────────────────────
    function _applyChanges() {
        var su = UsersState.selectedUser;
        if (!su)
            return ;
 // root: solo cambio de contraseña; el resto está oculto en la UI.
        if (root._isRoot) {
            if (root._localPassword.length > 0 && root._passwordsMatch)
                UsersState.changePassword(su.username, root._localPassword);

            return ;
        }
        if (root._localGecos !== su.gecos)
            UsersState.setGecos(su.username, root._localGecos);

        if (root._localIsAdmin !== su.isAdmin)
            UsersState.setAdmin(su.username, root._localIsAdmin);

        if (root._showPassword && root._localPassword.length > 0 && root._passwordsMatch)
            UsersState.changePassword(su.username, root._localPassword);

        if (UsersState.pendingAvatarTempPath !== "")
            UsersState.setAvatar(su.username, UsersState.pendingAvatarTempPath);

    }

    Component.onCompleted: _resetLocals()

    Connections {
        function onSelectedUsernameChanged() {
            root._resetLocals();
        }

        function onCreateModeChanged() {
            root._resetLocals();
        }

        function onRootUnlockedChanged() {
            root._resetLocals();
        }

        target: UsersState
    }

    // ──────────────────────────────────────────────────────────────────────
    // UI
    // ──────────────────────────────────────────────────────────────────────
    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 0
        spacing: 12

        // ── Header ───────────────────────────────────────────────────────
        ColumnLayout {
            Layout.fillWidth: true
            Layout.topMargin: 2
            spacing: 2

            Text {
                text: I18n.t("config.users.title", "Usuarios")
                color: Theme.text
                font.pixelSize: 22
                font.bold: true
                font.family: Theme.fontFamilyDisplay
            }

            Text {
                text: I18n.t("config.users.subtitle", "Configurar y crear usuarios")
                color: Theme.muted
                font.pixelSize: 12
                font.family: Theme.fontFamily
            }

        }

        // ── Separador bajo el header ───────────────────────────────────────
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 1
            color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
        }

        // ── Body: ListPanel + EditPanel ─────────────────────────────────
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 12

            // ── ListPanel (suelto) ───────────────────────────────────────
            Item {
                id: listPanel

                Layout.preferredWidth: 260
                Layout.fillHeight: true

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 8

                    // Botón "Añadir nuevo usuario"
                    Rectangle {
                        id: addBtn

                        Layout.fillWidth: true
                        implicitHeight: 36
                        radius: 8
                        scale: addBtnMA.pressed ? 0.94 : (addBtnHov.hovered ? 1.02 : 1.0)
                        color: addBtnMA.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22) : addBtnHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                        border.width: 1

                        HoverHandler {
                            id: addBtnHov
                        }

                        RowLayout {
                            anchors.centerIn: parent
                            spacing: 8

                            Text {
                                text: "+"
                                color: Theme.accent
                                font.pixelSize: 18
                                font.bold: true
                                font.family: Theme.fontFamily
                            }

                            Text {
                                text: I18n.t("config.users.add_new", "Añadir nuevo usuario")
                                color: Theme.text
                                font.pixelSize: 12
                                font.family: Theme.fontFamily
                                font.bold: true
                            }

                        }

                        MouseArea {
                            id: addBtnMA

                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                UsersState.createMode = true;
                                UsersState.selectedUsername = "";
                            }
                        }

                        Behavior on scale {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                            NumberAnimation {
                                duration: 120
                                easing.type: Easing.OutCubic
                            }

                        }

                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                            ColorAnimation {
                                duration: 100
                            }

                        }

                    }

                    // Separador
                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: 1
                        color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1)
                    }

                    // Lista de usuarios
                    ListView {
                        id: usersListView

                        // Sincronización del index actual con el estado global de usuarios
                        function syncCurrentIndex() {
                            if (UsersState.createMode || UsersState.selectedUsername === "" || !model) {
                                currentIndex = -1;
                                return ;
                            }
                            for (var i = 0; i < model.length; i++) {
                                if (model[i].username === UsersState.selectedUsername) {
                                    currentIndex = i;
                                    return ;
                                }
                            }
                            currentIndex = -1;
                        }

                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        spacing: 2
                        boundsBehavior: Flickable.StopAtBounds
                        model: UsersState.users
                        currentIndex: -1
                        onModelChanged: syncCurrentIndex()
                        Component.onCompleted: syncCurrentIndex()
                        highlightFollowsCurrentItem: true
                        highlightMoveDuration: 220
                        highlightMoveVelocity: -1

                        Connections {
                            function onSelectedUsernameChanged() {
                                usersListView.syncCurrentIndex();
                            }

                            function onCreateModeChanged() {
                                usersListView.syncCurrentIndex();
                            }

                            function onUsersRefreshed() {
                                usersListView.syncCurrentIndex();
                            }

                            target: UsersState
                        }

                        // Highlight deslizante y animado
                        highlight: Rectangle {
                            width: usersListView.width
                            height: 48
                            radius: 8
                            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.18)
                            opacity: usersListView.currentIndex >= 0 ? 1 : 0
                            z: 0

                            Behavior on opacity {
                                enabled: Theme.animationsEnabled

                                NumberAnimation {
                                    duration: 120
                                }

                            }

                            Behavior on y {
                                enabled: Theme.animationsEnabled

                                NumberAnimation {
                                    duration: 220
                                    easing.type: Easing.OutCubic
                                }

                            }

                        }
        ScrollBar.vertical: ScrollBar {
                            policy: ScrollBar.AsNeeded
                            visible: !Theme.hideScrollbars && (size < 1)

                            contentItem: Rectangle {
                                implicitWidth: 3
                                radius: 1.5
                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.45)
                            }

                        }

                        delegate: Rectangle {
                            id: userItem

                            required property var modelData
                            readonly property bool selected: UsersState.selectedUsername === modelData.username && !UsersState.createMode
                            readonly property bool hovered: itemMA.containsMouse

                            width: ListView.view.width
                            implicitHeight: 48
                            radius: 8
                            // El fondo seleccionado es ahora manejado por el Highlight del ListView
                            color: hovered && !selected ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.07) : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 10

                                // Avatar 32×32 circular
                                Item {
                                    Layout.preferredWidth: 32
                                    Layout.preferredHeight: 32

                                    ClippingRectangle {
                                        anchors.fill: parent
                                        radius: width / 2
                                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)

                                        Image {
                                            id: avatarSmall

                                            anchors.fill: parent
                                            source: userItem.modelData.avatarPath ?? ""
                                            fillMode: Image.PreserveAspectCrop
                                            smooth: true
                                            asynchronous: true
                                            visible: status === Image.Ready
                                        }

                                        Text {
                                            anchors.centerIn: parent
                                            visible: avatarSmall.status !== Image.Ready
                                            text: (userItem.modelData.username ?? "?").charAt(0).toUpperCase()
                                            color: Theme.accent
                                            font.pixelSize: 14
                                            font.bold: true
                                            font.family: Theme.fontFamily
                                        }

                                    }

                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: userItem.modelData.username ?? ""
                                    color: Theme.text
                                    font.pixelSize: 13
                                    font.family: Theme.fontFamily
                                    font.bold: userItem.selected
                                    elide: Text.ElideRight
                                }

                                Image {
                                    Layout.preferredWidth: 10
                                    Layout.preferredHeight: 10
                                    visible: userItem.selected || userItem.hovered
                                    source: Theme.iconsPath + "chevron-right.svg"
                                    sourceSize: Qt.size(10, 10)
                                    layer.enabled: true

                                    layer.effect: MultiEffect {
                                        colorization: 1
                                        colorizationColor: Theme.accent
                                    }

                                }

                            }

                            MouseArea {
                                id: itemMA

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    UsersState.createMode = false;
                                    UsersState.selectedUsername = userItem.modelData.username;
                                }
                            }

                            Behavior on color {
                                enabled: Theme.animationsEnabled

                                ColorAnimation {
                                    duration: 90
                                }

                            }

                        }

                    }

                }

            }

            // Separador vertical
            Rectangle {
                Layout.fillHeight: true
                Layout.topMargin: 4
                Layout.bottomMargin: 4
                implicitWidth: 1
                color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.08)
            }

            // ── EditPanel (suelto) ───────────────────────────────────────
            Item {
                id: editPanel

                readonly property bool hasContent: UsersState.createMode || UsersState.selectedUser !== null

                Layout.fillWidth: true
                Layout.fillHeight: true

                // Estado 1: placeholder vacío
                Text {
                    anchors.centerIn: parent
                    visible: !editPanel.hasContent
                    text: I18n.t("config.users.select_user", "Seleccioná un usuario")
                    color: Theme.muted
                    font.pixelSize: 14
                    font.family: Theme.fontFamily
                }

                // Estado 1.5: root locked → pedir contraseña antes de exponer data
                ColumnLayout {
                    anchors.centerIn: parent
                    width: Math.min(editPanel.width - 64, 360)
                    spacing: 14
                    visible: editPanel.hasContent && root._rootLocked

                    Image {
                        Layout.alignment: Qt.AlignHCenter
                        source: Theme.iconsPath + "lock.svg"
                        sourceSize.width: 48
                        sourceSize.height: 48
                        width: 48
                        height: 48
                        layer.enabled: true

                        layer.effect: MultiEffect {
                            colorization: 1
                            colorizationColor: Theme.accent
                        }

                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: I18n.t("config.users.root_locked_title", "Gestión de root")
                        color: Theme.text
                        font.pixelSize: 18
                        font.bold: true
                        font.family: Theme.fontFamilyDisplay
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: I18n.t("config.users.root_locked_desc", "Ingresá tu contraseña para gestionar la cuenta root.")
                        color: Theme.muted
                        font.pixelSize: 12
                        font.family: Theme.fontFamily
                    }

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 4
                        implicitWidth: unlockTxt.implicitWidth + 28
                        implicitHeight: 36
                        radius: 8
                        scale: unlockMA.pressed ? 0.94 : (unlockHov.hovered ? 1.02 : 1.0)
                        color: unlockMA.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42) : unlockHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.32) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.22)
                        border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55)
                        border.width: 1

                        HoverHandler {
                            id: unlockHov
                        }

                        Text {
                            id: unlockTxt

                            anchors.centerIn: parent
                            text: I18n.t("config.users.unlock", "Desbloquear")
                            color: Theme.accent
                            font.pixelSize: 12
                            font.bold: true
                            font.family: Theme.fontFamily
                        }

                        MouseArea {
                            id: unlockMA

                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: UsersState.unlockRoot()
                        }

                        Behavior on scale {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                            NumberAnimation {
                                duration: 120
                                easing.type: Easing.OutCubic
                            }

                        }

                        Behavior on color {
                            enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                            ColorAnimation {
                                duration: 100
                            }

                        }

                    }

                }

                // Estado 2: form
                ColumnLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 8
                    anchors.topMargin: 4
                    anchors.bottomMargin: 4
                    spacing: 14
                    visible: editPanel.hasContent && !root._rootLocked

                    // ── Header con avatar grande y nombre ────────────────
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignTop
                        spacing: 16

                        // Avatar 96×96 con hover overlay
                        Item {
                            Layout.preferredWidth: 96
                            Layout.preferredHeight: 96

                            ClippingRectangle {
                                id: bigAvatar

                                readonly property string _avatarSource: {
                                    if (UsersState.pendingAvatarTempPath !== "")
                                        return "file://" + UsersState.pendingAvatarTempPath;

                                    var su = UsersState.selectedUser;
                                    return (su && su.avatarPath) ? su.avatarPath : "";
                                }

                                anchors.fill: parent
                                radius: width / 2
                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)

                                Image {
                                    id: bigAvatarImg

                                    anchors.fill: parent
                                    source: bigAvatar._avatarSource
                                    fillMode: Image.PreserveAspectCrop
                                    smooth: true
                                    asynchronous: true
                                    visible: status === Image.Ready
                                }

                                Text {
                                    anchors.centerIn: parent
                                    visible: bigAvatarImg.status !== Image.Ready
                                    text: {
                                        if (UsersState.createMode)
                                            return "+";

                                        var su = UsersState.selectedUser;
                                        return su && su.username ? su.username.charAt(0).toUpperCase() : "?";
                                    }
                                    color: Theme.accent
                                    font.pixelSize: 38
                                    font.bold: true
                                    font.family: Theme.fontFamilyDisplay
                                }

                                // Overlay hover oscuro + icon photo
                                Rectangle {
                                    anchors.fill: parent
                                    color: "#000000"
                                    opacity: bigAvatarMA.containsMouse ? 0.45 : 0

                                    Behavior on opacity {
                                        enabled: Theme.animationsEnabled

                                        NumberAnimation {
                                            duration: 120
                                        }

                                    }

                                }

                                Image {
                                    anchors.centerIn: parent
                                    width: 32
                                    height: 32
                                    source: Theme.iconsPath + "photo.svg"
                                    sourceSize: Qt.size(32, 32)
                                    opacity: bigAvatarMA.containsMouse ? 1 : 0
                                    layer.enabled: true

                                    Behavior on opacity {
                                        enabled: Theme.animationsEnabled

                                        NumberAnimation {
                                            duration: 120
                                        }

                                    }

                                    layer.effect: MultiEffect {
                                        colorization: 1
                                        colorizationColor: Theme.text
                                    }

                                }

                                MouseArea {
                                    id: bigAvatarMA

                                    anchors.fill: parent
                                    hoverEnabled: true
                                    enabled: !root._isRoot
                                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onClicked: UsersState.openFilePicker()
                                }

                            }

                        }

                        // Nombre grande
                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 4

                            Text {
                                Layout.fillWidth: true
                                text: {
                                    if (UsersState.createMode)
                                        return I18n.t("config.users.new_user", "Nuevo usuario");

                                    var su = UsersState.selectedUser;
                                    if (!su)
                                        return "";

                                    return (su.gecos && su.gecos.length > 0) ? su.gecos : su.username;
                                }
                                color: Theme.text
                                font.pixelSize: 22
                                font.bold: true
                                font.family: Theme.fontFamilyDisplay
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                visible: !UsersState.createMode && UsersState.selectedUser && UsersState.selectedUser.gecos && UsersState.selectedUser.gecos.length > 0
                                text: UsersState.selectedUser ? "@" + UsersState.selectedUser.username : ""
                                color: Theme.muted
                                font.pixelSize: 12
                                font.family: Theme.fontFamily
                                elide: Text.ElideRight
                            }

                        }

                    }

                    // ── Field: Nombre (gecos) ────────────────────────────
                    ColumnLayout {
                        visible: !root._isRoot
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: I18n.t("config.users.field_name", "NOMBRE").toUpperCase()
                            color: Theme.muted
                            font.pixelSize: 11
                            font.family: Theme.fontFamily
                            font.letterSpacing: 1.2
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 36
                            radius: 8
                            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.08), 0.35)
                            border.color: gecosField.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                            border.width: 1

                            TextField {
                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.RightButton
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.RightButton) {
                                            sharedContextMenu.open(parent)
                                        }
                                    }
                                }
                                id: gecosField

                                selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                selectedTextColor: Theme.text
                                anchors.fill: parent
                                leftPadding: 10
                                rightPadding: 10
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                placeholderText: I18n.t("config.users.name_placeholder", "Nombre completo")
                                placeholderTextColor: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.55)
                                text: root._localGecos
                                background: null
                                onTextEdited: root._localGecos = text

                                cursorDelegate: Component {
                                    Rectangle {
                                        width: 3
                                        radius: 1.5
                                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                    }

                                }

                            }

                            Behavior on border.color {
                                enabled: Theme.animationsEnabled

                                ColorAnimation {
                                    duration: 120
                                }

                            }

                        }

                    }

                    // ── Field: Nombre de usuario (login) ─────────────────
                    ColumnLayout {
                        visible: !root._isRoot
                        Layout.fillWidth: true
                        spacing: 4

                        Text {
                            text: I18n.t("config.users.field_username", "NOMBRE DE USUARIO").toUpperCase()
                            color: Theme.muted
                            font.pixelSize: 11
                            font.family: Theme.fontFamily
                            font.letterSpacing: 1.2
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: 36
                            radius: 8
                            opacity: UsersState.createMode ? 1 : 0.55
                            color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.08), 0.35)
                            border.color: usernameField.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                            border.width: 1

                            TextField {
                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.RightButton
                                    onClicked: (mouse) => {
                                        if (mouse.button === Qt.RightButton) {
                                            sharedContextMenu.open(parent)
                                        }
                                    }
                                }
                                id: usernameField

                                selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                selectedTextColor: Theme.text
                                anchors.fill: parent
                                leftPadding: 10
                                rightPadding: 10
                                enabled: UsersState.createMode
                                color: Theme.text
                                font.family: Theme.fontFamily
                                font.pixelSize: 13
                                placeholderText: I18n.t("config.users.username_placeholder", "ej. juan")
                                placeholderTextColor: Qt.hsva(Theme.muted.hsvHue, Theme.muted.hsvSaturation, Theme.muted.hsvValue, 0.55)
                                text: root._localUsername
                                background: null
                                onTextEdited: root._localUsername = text

                                cursorDelegate: Component {
                                    Rectangle {
                                        width: 3
                                        radius: 1.5
                                        color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                    }

                                }

                            }

                            Behavior on border.color {
                                enabled: Theme.animationsEnabled

                                ColorAnimation {
                                    duration: 120
                                }

                            }

                        }

                        Text {
                            visible: UsersState.createMode && root._localUsername.length > 0 && !root._localUsernameValid
                            text: I18n.t("config.users.error_invalid_username", "Nombre inválido (letras minúsculas, números, guion bajo)")
                            color: Theme.warning
                            font.pixelSize: 11
                            font.family: Theme.fontFamily
                            wrapMode: Text.WordWrap
                            Layout.fillWidth: true
                        }

                    }

                    // ── Field: Tipo de usuario (dropdown) ────────────────
                    RowLayout {
                        visible: !root._isRoot
                        Layout.fillWidth: true
                        spacing: 10

                        Text {
                            text: I18n.t("config.users.field_user_type", "Tipo de usuario:")
                            color: Theme.text
                            font.pixelSize: 13
                            font.family: Theme.fontFamily
                        }

                        Item {
                            id: typeDropWrapper

                            // Deshabilitar dropdown si es el único admin y NO estamos creando
                            readonly property bool _dropEnabled: UsersState.createMode || !UsersState.isLastAdmin

                            Layout.fillWidth: true
                            implicitHeight: 32
                            opacity: _dropEnabled ? 1 : 0.4

                            Rectangle {
                                id: typeDropdown

                                anchors.fill: parent
                                radius: 8
                                color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.06), 0.35)
                                border.color: typePopup.visible ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                                border.width: 1

                                RowLayout {
                                    spacing: 6

                                    anchors {
                                        fill: parent
                                        leftMargin: 10
                                        rightMargin: 8
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: root._localIsAdmin ? I18n.t("config.users.type_admin", "Administrador") : I18n.t("config.users.type_standard", "Estándar")
                                        color: Theme.text
                                        font.pixelSize: 12
                                        font.family: Theme.fontFamily
                                        elide: Text.ElideRight
                                    }

                                    Image {
                                        width: 12
                                        height: 12
                                        source: Theme.iconsPath + "chevron-down.svg"
                                        sourceSize: Qt.size(12, 12)
                                        rotation: typePopup.visible ? 0 : 180
                                        layer.enabled: true

                                        Behavior on rotation {
                                            enabled: Theme.animationsEnabled

                                            NumberAnimation {
                                                duration: 220
                                                easing.type: Easing.OutCubic
                                            }

                                        }

                                        layer.effect: MultiEffect {
                                            colorization: 1
                                            colorizationColor: Theme.muted
                                        }

                                    }

                                }

                                MouseArea {
                                    anchors.fill: parent
                                    enabled: typeDropWrapper._dropEnabled
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: typePopup.visible ? typePopup.close() : typePopup.open()
                                }

                                Behavior on border.color {
                                    enabled: Theme.animationsEnabled

                                    ColorAnimation {
                                        duration: 120
                                    }

                                }

                            }

                            // Popup en overlay (escapa clip)
                            Popup {
                                id: typePopup

                                y: typeDropdown.height + 4
                                width: typeDropdown.width
                                padding: 4
                                closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

                                enter: Transition {
                                    enabled: Theme.animationsEnabled

                                    NumberAnimation {
                                        property: "opacity"
                                        from: 0
                                        to: 1
                                        duration: 140
                                        easing.type: Easing.OutCubic
                                    }

                                }

                                exit: Transition {
                                    enabled: Theme.animationsEnabled

                                    NumberAnimation {
                                        property: "opacity"
                                        from: 1
                                        to: 0
                                        duration: 110
                                    }

                                }

                                background: Rectangle {
                                    radius: 8
                                    color: Qt.hsva(Theme.surface.hsvHue, Math.min(1, Theme.surface.hsvSaturation), Math.min(1, Theme.surface.hsvValue + 0.06), 1)
                                    border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                    border.width: 1
                                }

                                contentItem: ColumnLayout {
                                    spacing: 1

                                    Repeater {
                                        model: [{
                                            "value": true,
                                            "label": I18n.t("config.users.type_admin", "Administrador")
                                        }, {
                                            "value": false,
                                            "label": I18n.t("config.users.type_standard", "Estándar")
                                        }]

                                        delegate: Rectangle {
                                            id: typeItem

                                            required property var modelData
                                            readonly property bool active: modelData.value === root._localIsAdmin

                                            Layout.fillWidth: true
                                            implicitHeight: 28
                                            radius: 6
                                            color: typeItem.active ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28) : typeItemHov.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                                            border.color: typeItemHov.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.4) : "transparent"
                                            border.width: 1

                                            HoverHandler {
                                                id: typeItemHov
                                            }

                                            Text {
                                                text: typeItem.modelData.label
                                                color: typeItem.active || typeItemHov.containsMouse ? Theme.accent : Theme.text
                                                font.pixelSize: 11
                                                font.bold: typeItem.active
                                                font.family: Theme.fontFamily
                                                elide: Text.ElideRight

                                                anchors {
                                                    verticalCenter: parent.verticalCenter
                                                    left: parent.left
                                                    leftMargin: 8
                                                    right: parent.right
                                                    rightMargin: 8
                                                }

                                            }

                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: {
                                                    root._localIsAdmin = typeItem.modelData.value;
                                                    typePopup.close();
                                                }
                                            }

                                            Behavior on color {
                                                enabled: Theme.animationsEnabled

                                                ColorAnimation {
                                                    duration: 80
                                                }

                                            }

                                            Behavior on border.color {
                                                enabled: Theme.animationsEnabled

                                                ColorAnimation {
                                                    duration: 80
                                                }

                                            }

                                        }

                                    }

                                }

                            }

                        }

                    }

                    // Mensaje auxiliar si está bloqueado por last admin
                    Text {
                        Layout.fillWidth: true
                        visible: !UsersState.createMode && UsersState.isLastAdmin
                        text: I18n.t("config.users.last_admin_lock", "Es el único administrador del sistema")
                        color: Theme.muted
                        font.pixelSize: 11
                        font.italic: true
                        font.family: Theme.fontFamily
                        wrapMode: Text.WordWrap
                    }

                    // ── Bloque contraseña ────────────────────────────────
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        // Botón toggle (solo edición no-root; root y create
                        // muestran los campos desplegados desde el inicio).
                        Rectangle {
                            id: pwToggleBtn

                            Layout.fillWidth: true
                            visible: !UsersState.createMode && !root._isRoot
                            implicitHeight: 36
                            radius: 8
                            color: pwToggleMA.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.2) : pwToggleHov.containsMouse ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.12) : "transparent"
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.2)
                            border.width: 1

                            HoverHandler {
                                id: pwToggleHov
                            }

                            RowLayout {
                                spacing: 8

                                anchors {
                                    fill: parent
                                    leftMargin: 12
                                    rightMargin: 10
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: I18n.t("config.users.change_password", "Cambiar contraseña")
                                    color: Theme.text
                                    font.pixelSize: 12
                                    font.family: Theme.fontFamily
                                }

                                Image {
                                    width: 12
                                    height: 12
                                    source: Theme.iconsPath + "chevron-down.svg"
                                    sourceSize: Qt.size(12, 12)
                                    rotation: root._showPassword ? 0 : 180
                                    layer.enabled: true

                                    Behavior on rotation {
                                        enabled: Theme.animationsEnabled

                                        NumberAnimation {
                                            duration: 220
                                            easing.type: Easing.OutCubic
                                        }

                                    }

                                    layer.effect: MultiEffect {
                                        colorization: 1
                                        colorizationColor: Theme.muted
                                    }

                                }

                            }

                            MouseArea {
                                id: pwToggleMA

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root._showPassword = !root._showPassword
                            }

                            Behavior on color {
                                enabled: Theme.animationsEnabled

                                ColorAnimation {
                                    duration: 100
                                }

                            }

                        }

                        // Campos contraseña
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            visible: root._showPassword

                            // Nueva contraseña
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                Text {
                                    text: I18n.t("config.users.new_password", "NUEVA CONTRASEÑA").toUpperCase()
                                    color: Theme.muted
                                    font.pixelSize: 11
                                    font.family: Theme.fontFamily
                                    font.letterSpacing: 1.2
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 36
                                    radius: 8
                                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.08), 0.35)
                                    border.color: pwField.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                                    border.width: 1

                                    TextField {
                                        MouseArea {
                                            anchors.fill: parent
                                            acceptedButtons: Qt.RightButton
                                            onClicked: (mouse) => {
                                                if (mouse.button === Qt.RightButton) {
                                                    sharedContextMenu.open(parent)
                                                }
                                            }
                                        }
                                        id: pwField

                                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                        selectedTextColor: Theme.text
                                        anchors.fill: parent
                                        leftPadding: 10
                                        rightPadding: 10
                                        echoMode: TextInput.Password
                                        color: Theme.text
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 13
                                        text: root._localPassword
                                        background: null
                                        onTextEdited: root._localPassword = text

                                        cursorDelegate: Component {
                                            Rectangle {
                                                width: 3
                                                radius: 1.5
                                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                            }

                                        }

                                    }

                                    Behavior on border.color {
                                        enabled: Theme.animationsEnabled

                                        ColorAnimation {
                                            duration: 120
                                        }

                                    }

                                }

                            }

                            // Confirmar contraseña
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 4

                                Text {
                                    text: I18n.t("config.users.confirm_password", "CONFIRMAR CONTRASEÑA").toUpperCase()
                                    color: Theme.muted
                                    font.pixelSize: 11
                                    font.family: Theme.fontFamily
                                    font.letterSpacing: 1.2
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    implicitHeight: 36
                                    radius: 8
                                    color: Qt.hsva(Theme.surface.hsvHue, Theme.surface.hsvSaturation, Math.min(1, Theme.surface.hsvValue + 0.08), 0.35)
                                    border.color: pwConfirmField.activeFocus ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55) : Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
                                    border.width: 1

                                    TextField {
                                        MouseArea {
                                            anchors.fill: parent
                                            acceptedButtons: Qt.RightButton
                                            onClicked: (mouse) => {
                                                if (mouse.button === Qt.RightButton) {
                                                    sharedContextMenu.open(parent)
                                                }
                                            }
                                        }
                                        id: pwConfirmField

                                        selectionColor: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
                                        selectedTextColor: Theme.text
                                        anchors.fill: parent
                                        leftPadding: 10
                                        rightPadding: 10
                                        echoMode: TextInput.Password
                                        color: Theme.text
                                        font.family: Theme.fontFamily
                                        font.pixelSize: 13
                                        text: root._localPasswordConfirm
                                        background: null
                                        onTextEdited: root._localPasswordConfirm = text

                                        cursorDelegate: Component {
                                            Rectangle {
                                                width: 3
                                                radius: 1.5
                                                color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.65)
                                            }

                                        }

                                    }

                                    Behavior on border.color {
                                        enabled: Theme.animationsEnabled

                                        ColorAnimation {
                                            duration: 120
                                        }

                                    }

                                }

                            }

                            // Mensaje de mismatch
                            Text {
                                Layout.fillWidth: true
                                visible: root._localPassword.length > 0 && !root._passwordsMatch
                                text: I18n.t("config.users.password_mismatch", "Las contraseñas no coinciden")
                                color: Theme.warning
                                font.pixelSize: 11
                                font.family: Theme.fontFamily
                                wrapMode: Text.WordWrap
                            }

                        }

                    }

                    // Spacer vertical para empujar el footer abajo
                    Item {
                        Layout.fillHeight: true
                    }

                    // ── Footer botones ───────────────────────────────────
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 12
                        spacing: 8

                        // Botón Eliminar (solo edición, no es uno mismo, no es last admin)
                        Rectangle {
                            id: deleteBtn

                            readonly property bool _canDelete: {
                                if (UsersState.createMode)
                                    return false;

                                var su = UsersState.selectedUser;
                                if (!su)
                                    return false;

                                if (su.username === "root")
                                    return false;

                                if (su.username === Quickshell.env("USER"))
                                    return false;

                                if (su.isAdmin && UsersState.isLastAdmin)
                                    return false;

                                return true;
                            }

                            visible: _canDelete
                            implicitWidth: deleteTxt.implicitWidth + 24
                            implicitHeight: 36
                            radius: 8
                            scale: deleteMA.pressed ? 0.94 : (deleteHov.hovered ? 1.02 : 1.0)
                            color: deleteMA.pressed ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.28) : deleteHov.hovered ? Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.16) : "transparent"
                            border.color: Qt.hsva(Theme.warning.hsvHue, Theme.warning.hsvSaturation, Theme.warning.hsvValue, 0.55)
                            border.width: 1

                            HoverHandler {
                                id: deleteHov
                            }

                            Text {
                                id: deleteTxt

                                anchors.centerIn: parent
                                text: I18n.t("config.users.delete_user", "Eliminar")
                                color: Theme.warning
                                font.pixelSize: 12
                                font.family: Theme.fontFamily
                                font.bold: true
                            }

                            MouseArea {
                                id: deleteMA

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    var su = UsersState.selectedUser;
                                    if (su)
                                        UsersState.deleteUser(su.username);

                                }
                            }

                            Behavior on scale {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                                NumberAnimation {
                                    duration: 120
                                    easing.type: Easing.OutCubic
                                }
                            }

                            Behavior on color {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                                ColorAnimation {
                                    duration: 100
                                }
                            }

                        }

                        // Spacer
                        Item {
                            Layout.fillWidth: true
                        }

                        // Botón Cancelar (solo si hay algo para cancelar)
                        Rectangle {
                            id: cancelBtn

                            visible: UsersState.createMode || root.dirty
                            implicitWidth: cancelTxt.implicitWidth + 28
                            implicitHeight: 36
                            radius: 8
                            scale: cancelMA.pressed ? 0.94 : (cancelHov.hovered ? 1.02 : 1.0)
                            color: cancelMA.pressed ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.16) : cancelHov.hovered ? Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.1) : "transparent"
                            border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.25)
                            border.width: 1

                            HoverHandler {
                                id: cancelHov
                            }

                            Text {
                                id: cancelTxt

                                anchors.centerIn: parent
                                text: I18n.t("config.users.cancel", "Cancelar")
                                color: Theme.text
                                font.pixelSize: 12
                                font.family: Theme.fontFamily
                            }

                            MouseArea {
                                id: cancelMA

                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (UsersState.createMode)
                                        UsersState.createMode = false;
                                    else
                                        root._resetLocals();
                                }
                            }

                            Behavior on scale {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                                NumberAnimation {
                                    duration: 120
                                    easing.type: Easing.OutCubic
                                }
                            }

                            Behavior on color {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                                ColorAnimation {
                                    duration: 100
                                }
                            }

                        }

                        // Botón Aplicar / Crear (filled accent)
                        Rectangle {
                            id: primaryBtn

                            readonly property bool _isCreate: UsersState.createMode
                            readonly property bool _enabled: {
                                if (_isCreate)
                                    return root._localUsernameValid && root._passwordsFilled && root._passwordsMatch;

                                return root.dirty && (!root._showPassword || root._localPassword.length === 0 || root._passwordsMatch);
                            }

                            implicitWidth: primaryTxt.implicitWidth + 32
                            implicitHeight: 36
                            radius: 8
                            opacity: _enabled ? 1 : 0.45
                            scale: primaryMA.pressed ? 0.94 : (primaryHov.hovered && _enabled ? 1.02 : 1.0)
                            color: primaryMA.pressed ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.55) : primaryHov.hovered ? Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.42) : Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)

                            HoverHandler {
                                id: primaryHov
                            }

                            Text {
                                id: primaryTxt

                                anchors.centerIn: parent
                                text: primaryBtn._isCreate ? I18n.t("config.users.create", "Crear") : I18n.t("config.users.apply", "Aplicar")
                                color: Theme.text
                                font.pixelSize: 12
                                font.family: Theme.fontFamily
                                font.bold: true
                            }

                            MouseArea {
                                id: primaryMA

                                anchors.fill: parent
                                enabled: primaryBtn._enabled
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ForbiddenCursor
                                onClicked: {
                                    if (primaryBtn._isCreate)
                                        UsersState.createUser(root._localUsername, root._localGecos, root._localPassword, root._localIsAdmin);
                                    else
                                        root._applyChanges();
                                }
                            }

                            Behavior on scale {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                                NumberAnimation {
                                    duration: 120
                                    easing.type: Easing.OutCubic
                                }
                            }

                            Behavior on color {
                                enabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

                                ColorAnimation {
                                    duration: 100
                                }
                            }

                        }

                    }

                }

            }

        }

    }

    UsersAvatarCropper {
        id: cropperOverlay

        anchors.fill: parent
        z: 100
    }

    ContextMenu {
        id: sharedContextMenu
    }
}
