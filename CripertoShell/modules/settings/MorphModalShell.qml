import QtQuick
import QtQuick.Effects
import QtQuick.Layouts
import CripertoShell 1.0

// MorphModalShell.qml — Tarjeta modal flotante con animación Morph expand/contract
// portado fielmente de TrashModal.qml / NotesSettingsModal.qml (qs-notes),
// con fondo exterior transparente y blur intenso sin oscurecimiento.
Item {
    id: shellRoot

    property bool isOpen: false
    property bool isClosing: false
    property bool isFromButton: false
    property bool originOverlayEnabled: true
    readonly property bool modalActive: isOpen || isClosing
    readonly property bool isShowing: isOpen && !isClosing
    readonly property bool _animEnabled: Theme.animationsEnabled && !GamemodeService.gamemodeActive

    property Item originButtonItem: null
    property var contextMenu: null
    property real maxModalWidth: 500
    property real maxModalHeight: 500
    property string originIconName: ""
    property rect originRect: Qt.rect(0, 0, 40, 40)

    property string _originText: ""
    property string _originIconSource: ""
    property int _originIconSize: 13
    property color _originColor: "#000000"
    property color _originTextColor: "#000000"
    property int _originFontSize: 11

    default property alias modalContent: contentContainer.data

    signal closed()

    readonly property real targetWidth: Math.max(240, Math.min(shellRoot.width - 36, shellRoot.maxModalWidth))
    readonly property real targetHeight: Math.max(200, Math.min(shellRoot.height - 36, shellRoot.maxModalHeight))

    anchors.fill: parent
    z: 100
    visible: isOpen || isClosing || opacity > 0
    opacity: (isOpen || isClosing) ? 1.0 : 0.0

    function _setOriginHidden(btn, hidden) {
        if (!btn) return;
        try {
            if (btn.morphedOut !== undefined) {
                btn.morphedOut = hidden;
            }
        } catch (e) {
            console.warn("[MorphModalShell] Failed to toggle morphedOut:", e);
        }
    }

    function _captureOriginStyle(btn) {
        _originText = (btn && btn.text !== undefined) ? String(btn.text) : "";
        var btnIcon = (btn && btn.iconSource !== undefined) ? String(btn.iconSource) : "";
        if (btnIcon !== "") {
            _originIconSource = btnIcon;
        } else if (!btn || _originText === "") {
            // Solo usar originIconName cuando no hay botón origen o es ícono sin texto
            _originIconSource = shellRoot.originIconName !== "" ? (Theme.iconsPath + shellRoot.originIconName) : "";
        } else {
            _originIconSource = "";
        }
        _originIconSize = (btn && btn.iconSize !== undefined) ? btn.iconSize : 13;
        _originColor = (btn && btn.btnColor !== undefined) ? btn.btnColor : Theme.accent;
        _originTextColor = (btn && btn.textColor !== undefined) ? btn.textColor : _originColor;
        _originFontSize = (btn && btn.fontSize !== undefined) ? btn.fontSize : 11;
    }

    function _releaseOrigin() {
        _setOriginHidden(shellRoot.originButtonItem, false);
        shellRoot.originButtonItem = null;
    }

    Connections {
        target: shellRoot.originButtonItem
        ignoreUnknownSignals: true
        function onDestroyed() {
            shellRoot.originButtonItem = null;
            shellRoot.isFromButton = false;
        }
    }

    Component.onDestruction: shellRoot._releaseOrigin()

    function _measureOriginRect(btn) {
        if (!btn) return null;
        try {
            if (!btn.visible || btn.width <= 0 || btn.height <= 0) return null;
            var origin = btn.mapToItem(shellRoot, 0, 0);
            return Qt.rect(Math.round(origin.x), Math.round(origin.y), Math.round(btn.width), Math.round(btn.height));
        } catch (e) {
            console.warn("[MorphModalShell] Failed to measure origin rect:", e);
            return null;
        }
    }

    function openFrom(originItem) {
        if (isOpen && !isClosing) return;
        closeCardAnim.stop();
        fadeCloseAnim.stop();

        if (shellRoot.originButtonItem && shellRoot.originButtonItem !== originItem) {
            _setOriginHidden(shellRoot.originButtonItem, false);
        }

        shellRoot.originButtonItem = originItem || null;
        _captureOriginStyle(originItem);
        var rect = _measureOriginRect(originItem);
        if (rect) {
            originRect = rect;
            isFromButton = true;
            _setOriginHidden(shellRoot.originButtonItem, true);
        } else {
            originRect = Qt.rect(
                Math.round((shellRoot.width - targetWidth) / 2),
                Math.round((shellRoot.height - targetHeight) / 2),
                targetWidth,
                targetHeight
            );
            isFromButton = false;
        }

        isOpen = true;
        isClosing = false;

        if (!shellRoot._animEnabled) {
            _applyOpenFinalState();
            Qt.callLater(() => { modalFocusScope.forceActiveFocus(); });
            return;
        }

        if (isFromButton) {
            card.x = originRect.x;
            card.y = originRect.y;
            card.width = originRect.width > 0 ? originRect.width : 38;
            card.height = originRect.height > 0 ? originRect.height : 38;
            card.radius = 8;
            cardBtnContent.opacity = 1.0;
            modalBgGroup.opacity = 0.0;
            modalContentLayout.opacity = 0.0;
            openCardAnim.restart();
        } else {
            card.x = Math.round((shellRoot.width - targetWidth) / 2);
            card.y = Math.round((shellRoot.height - targetHeight) / 2);
            card.width = targetWidth;
            card.height = targetHeight;
            card.radius = 16;
            cardBtnContent.opacity = 0.0;
            modalBgGroup.opacity = 0.0;
            modalContentLayout.opacity = 0.0;
            fadeOpenAnim.restart();
        }
        Qt.callLater(() => { modalFocusScope.forceActiveFocus(); });
    }

    function _applyOpenFinalState() {
        card.x = Math.round((shellRoot.width - targetWidth) / 2);
        card.y = Math.round((shellRoot.height - targetHeight) / 2);
        card.width = targetWidth;
        card.height = targetHeight;
        card.radius = 16;
        cardBtnContent.opacity = 0.0;
        modalBgGroup.opacity = 1.0;
        modalContentLayout.opacity = 1.0;
    }

    function _finishClose() {
        shellRoot.isOpen = false;
        shellRoot.isClosing = false;
        shellRoot._releaseOrigin();
        shellRoot.closed();
    }

    function _applyCloseFinalState() {
        card.x = shellRoot.originRect.x;
        card.y = shellRoot.originRect.y;
        card.width = (shellRoot.originRect.width > 0 ? shellRoot.originRect.width : 38);
        card.height = (shellRoot.originRect.height > 0 ? shellRoot.originRect.height : 38);
        card.radius = 8;
        _finishClose();
    }

    on_AnimEnabledChanged: {
        if (!_animEnabled) {
            if (openCardAnim.running || fadeOpenAnim.running) {
                openCardAnim.stop();
                fadeOpenAnim.stop();
                _applyOpenFinalState();
            }
            if (closeCardAnim.running || fadeCloseAnim.running) {
                closeCardAnim.stop();
                fadeCloseAnim.stop();
                _applyCloseFinalState();
            }
        }
    }

    function close() {
        if (contextMenu && contextMenu.visible) {
            contextMenu.close();
        }
        if (!isOpen || isClosing) return;
        openCardAnim.stop();
        fadeOpenAnim.stop();

        if (isFromButton && originButtonItem) {
            var curRect = _measureOriginRect(originButtonItem);
            if (curRect) {
                originRect = curRect;
            }
        }

        if (!shellRoot._animEnabled) {
            _finishClose();
            return;
        }

        if (!isFromButton) {
            isClosing = true;
            fadeCloseAnim.restart();
            return;
        }

        isClosing = true;
        closeCardAnim.restart();
    }

    ParallelAnimation {
        id: fadeOpenAnim
        NumberAnimation { target: modalBgGroup; property: "opacity"; to: 1.0; duration: shellRoot._animEnabled ? 150 : 0; easing.type: Easing.OutCubic }
        NumberAnimation { target: modalContentLayout; property: "opacity"; to: 1.0; duration: shellRoot._animEnabled ? 150 : 0; easing.type: Easing.OutCubic }
    }

    ParallelAnimation {
        id: fadeCloseAnim
        NumberAnimation { target: modalBgGroup; property: "opacity"; to: 0.0; duration: shellRoot._animEnabled ? 120 : 0; easing.type: Easing.OutCubic }
        NumberAnimation { target: modalContentLayout; property: "opacity"; to: 0.0; duration: shellRoot._animEnabled ? 120 : 0; easing.type: Easing.OutCubic }
        onFinished: shellRoot._finishClose()
    }

    ParallelAnimation {
        id: openCardAnim

        NumberAnimation { target: card; property: "x"; to: Math.round((shellRoot.width - shellRoot.targetWidth) / 2); duration: shellRoot._animEnabled ? 220 : 0; easing.type: Easing.OutCubic }
        NumberAnimation { target: card; property: "y"; to: Math.round((shellRoot.height - shellRoot.targetHeight) / 2); duration: shellRoot._animEnabled ? 220 : 0; easing.type: Easing.OutCubic }
        NumberAnimation { target: card; property: "width"; to: shellRoot.targetWidth; duration: shellRoot._animEnabled ? 220 : 0; easing.type: Easing.OutCubic }
        NumberAnimation { target: card; property: "height"; to: shellRoot.targetHeight; duration: shellRoot._animEnabled ? 220 : 0; easing.type: Easing.OutCubic }
        NumberAnimation { target: card; property: "radius"; to: 16; duration: shellRoot._animEnabled ? 200 : 0; easing.type: Easing.OutCubic }
        NumberAnimation { target: cardBtnContent; property: "opacity"; to: 0.0; duration: shellRoot._animEnabled ? 100 : 0; easing.type: Easing.OutCubic }
        NumberAnimation { target: modalBgGroup; property: "opacity"; to: 1.0; duration: shellRoot._animEnabled ? 200 : 0; easing.type: Easing.OutCubic }

        SequentialAnimation {
            PauseAnimation { duration: shellRoot._animEnabled ? 60 : 0 }
            NumberAnimation { target: modalContentLayout; property: "opacity"; to: 1.0; duration: shellRoot._animEnabled ? 160 : 0; easing.type: Easing.OutCubic }
        }
    }

    ParallelAnimation {
        id: closeCardAnim

        NumberAnimation { target: modalContentLayout; property: "opacity"; to: 0.0; duration: shellRoot._animEnabled ? 120 : 0; easing.type: Easing.OutCubic }
        NumberAnimation { target: modalBgGroup; property: "opacity"; to: 0.0; duration: shellRoot._animEnabled ? 200 : 0; easing.type: Easing.OutCubic }

        NumberAnimation { target: card; property: "x"; to: shellRoot.originRect.x; duration: shellRoot._animEnabled ? 200 : 0; easing.type: Easing.OutCubic }
        NumberAnimation { target: card; property: "y"; to: shellRoot.originRect.y; duration: shellRoot._animEnabled ? 200 : 0; easing.type: Easing.OutCubic }
        NumberAnimation { target: card; property: "width"; to: (shellRoot.originRect.width > 0 ? shellRoot.originRect.width : 38); duration: shellRoot._animEnabled ? 200 : 0; easing.type: Easing.OutCubic }
        NumberAnimation { target: card; property: "height"; to: (shellRoot.originRect.height > 0 ? shellRoot.originRect.height : 38); duration: shellRoot._animEnabled ? 200 : 0; easing.type: Easing.OutCubic }
        NumberAnimation { target: card; property: "radius"; to: 8; duration: shellRoot._animEnabled ? 180 : 0; easing.type: Easing.OutCubic }

        SequentialAnimation {
            PauseAnimation { duration: shellRoot._animEnabled ? 60 : 0 }
            NumberAnimation { target: cardBtnContent; property: "opacity"; to: 1.0; duration: shellRoot._animEnabled ? 130 : 0; easing.type: Easing.OutCubic }
        }

        onFinished: shellRoot._applyCloseFinalState()
    }

    onWidthChanged: {
        if (isOpen && !isClosing && !openCardAnim.running) {
            card.x = Math.round((width - targetWidth) / 2);
            card.width = targetWidth;
        }
    }
    onHeightChanged: {
        if (isOpen && !isClosing && !openCardAnim.running) {
            card.y = Math.round((height - targetHeight) / 2);
            card.height = targetHeight;
        }
    }

    // Fondo completamente transparente (bloquea hover, clicks y scroll del menú subyacente)
    Rectangle {
        id: backdrop
        anchors.fill: parent
        color: "transparent"
        visible: shellRoot.isOpen || shellRoot.isClosing

        HoverHandler {
            enabled: shellRoot.modalActive
            blocking: true
        }

        MouseArea {
            anchors.fill: parent
            enabled: shellRoot.isOpen
            hoverEnabled: true
            acceptedButtons: Qt.AllButtons
            onClicked: shellRoot.close()
            onWheel: (wheel) => { wheel.accepted = true; }
        }
    }

    // Tarjeta flotante principal con Morph SpringAnimation
    Rectangle {
        id: card
        x: Math.round((shellRoot.width - shellRoot.targetWidth) / 2)
        y: Math.round((shellRoot.height - shellRoot.targetHeight) / 2)
        width: shellRoot.targetWidth
        height: shellRoot.targetHeight
        radius: 16
        color: "transparent"
        clip: true

        // Único botón morfable (reemplaza visualmente al botón origen mientras está desprendido)
        Rectangle {
            id: cardBtnBg
            anchors.fill: parent
            radius: card.radius
            readonly property real _h: shellRoot._originColor.hsvHue >= 0 ? shellRoot._originColor.hsvHue : 0.0
            readonly property real _s: shellRoot._originColor.hsvSaturation
            readonly property real _v: shellRoot._originColor.hsvValue
            color: Qt.hsva(_h, _s, _v, 0.28)
            visible: shellRoot.isFromButton && shellRoot.originOverlayEnabled && opacity > 0
            opacity: 1.0 - modalBgGroup.opacity
        }

        // Borde cristalino y fondo neutro (sin aclarar ni oscurecer la ventana completa)
        Item {
            id: modalBgGroup
            anchors.fill: parent
            opacity: 0.0

            Rectangle {
                id: cardBgTint
                anchors.fill: parent
                radius: card.radius
                color: (!HyprlandConfig.blurEnabled || GamemodeService.gamemodeActive)
                    ? Qt.hsva(
                        Theme.surface.hsvHue >= 0 ? Theme.surface.hsvHue : 0.0,
                        Math.min(1, Theme.surface.hsvSaturation),
                        Theme.surface.hsvValue,
                        0.94
                    )
                    : "transparent"
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.16)
                border.width: 1
            }
        }

        // Contenido exacto del único botón morfable durante la transición
        Item {
            id: cardBtnContent
            anchors.centerIn: parent
            width: Math.min(parent.width, (shellRoot.originRect.width > 0) ? shellRoot.originRect.width : 38)
            height: Math.min(parent.height, (shellRoot.originRect.height > 0) ? shellRoot.originRect.height : 38)
            visible: shellRoot.isFromButton && shellRoot.originOverlayEnabled && opacity > 0 && (shellRoot._originIconSource !== "" || shellRoot._originText !== "")
            opacity: 0.0
            z: 10
            clip: true

            RowLayout {
                anchors.centerIn: parent
                spacing: 6

                Image {
                    visible: shellRoot._originIconSource !== ""
                    width: shellRoot._originIconSize
                    height: shellRoot._originIconSize
                    sourceSize: Qt.size(shellRoot._originIconSize, shellRoot._originIconSize)
                    source: shellRoot._originIconSource
                    layer.enabled: visible
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: shellRoot._originTextColor
                    }
                }

                Text {
                    visible: shellRoot._originText !== ""
                    text: shellRoot._originText
                    color: shellRoot._originTextColor
                    font {
                        pixelSize: shellRoot._originFontSize
                        bold: true
                        family: Theme.fontFamily
                    }
                }
            }
        }

        // Captura hover, clicks y scroll dentro de la tarjeta
        Item {
            anchors.fill: parent

            HoverHandler {
                enabled: shellRoot.modalActive
                blocking: true
            }

            MouseArea {
                anchors.fill: parent
                enabled: shellRoot.isOpen
                hoverEnabled: true
                acceptedButtons: Qt.AllButtons
                onClicked: {}
                onWheel: (wheel) => { wheel.accepted = true; }
            }
        }

        FocusScope {
            id: modalFocusScope
            anchors.fill: parent
            focus: shellRoot.isOpen
            Keys.onEscapePressed: {
                if (shellRoot.contextMenu && shellRoot.contextMenu.visible) {
                    shellRoot.contextMenu.close();
                } else {
                    shellRoot.close();
                }
            }

            Item {
                id: modalContentLayout
                anchors.fill: parent
                opacity: 0.0
                visible: opacity > 0

                Item {
                    id: contentContainer
                    anchors.fill: parent
                }
            }
        }
    }
}
