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
    readonly property bool modalActive: isOpen || isClosing
    readonly property bool isShowing: isOpen && !isClosing

    property Item originButtonItem: null
    property var contextMenu: null
    property real maxModalWidth: 500
    property real maxModalHeight: 500
    property string originIconName: ""
    property rect originRect: Qt.rect(0, 0, 40, 40)

    property string _originText: ""
    property string _originIconSource: ""
    property color _originColor: "#000000"
    property int _originFontSize: 11
    property bool _originSubtle: false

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
        } catch (e) {}
    }

    function _captureOriginStyle(btn) {
        _originText = (btn && btn.text !== undefined) ? String(btn.text) : "";
        _originIconSource = (btn && btn.iconSource !== undefined && btn.iconSource !== "")
            ? String(btn.iconSource)
            : (shellRoot.originIconName !== "" ? (Theme.iconsPath + shellRoot.originIconName) : "");
        _originColor = (btn && btn.btnColor !== undefined) ? btn.btnColor : Theme.accent;
        _originFontSize = (btn && btn.fontSize !== undefined) ? btn.fontSize : 11;
        _originSubtle = (btn && btn.subtle !== undefined) ? !!btn.subtle : false;
    }

    function _releaseOrigin() {
        _setOriginHidden(shellRoot.originButtonItem, false);
        shellRoot.originButtonItem = null;
    }

    Component.onDestruction: shellRoot._releaseOrigin()

    function _measureOriginRect(btn) {
        if (!btn) return null;
        try {
            if (!btn.visible || btn.width <= 0 || btn.height <= 0) return null;
            var origin = btn.mapToItem(shellRoot, 0, 0);
            return Qt.rect(Math.round(origin.x), Math.round(origin.y), Math.round(btn.width), Math.round(btn.height));
        } catch (e) {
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

        if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) {
            card.x = Math.round((shellRoot.width - targetWidth) / 2);
            card.y = Math.round((shellRoot.height - targetHeight) / 2);
            card.width = targetWidth;
            card.height = targetHeight;
            card.radius = 16;
            cardBtnContent.opacity = 0.0;
            modalBgGroup.opacity = 1.0;
            modalContentLayout.opacity = 1.0;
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

        if (!Theme.animationsEnabled || GamemodeService.gamemodeActive) {
            isOpen = false;
            isClosing = false;
            shellRoot._releaseOrigin();
            closed();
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
        id: openCardAnim

        SpringAnimation { target: card; property: "x"; to: Math.round((shellRoot.width - shellRoot.targetWidth) / 2); spring: 3.5; damping: 0.38; mass: 0.85; epsilon: 0.25 }
        SpringAnimation { target: card; property: "y"; to: Math.round((shellRoot.height - shellRoot.targetHeight) / 2); spring: 3.5; damping: 0.38; mass: 0.85; epsilon: 0.25 }
        SpringAnimation { target: card; property: "width"; to: shellRoot.targetWidth; spring: 3.5; damping: 0.38; mass: 0.85; epsilon: 0.25 }
        SpringAnimation { target: card; property: "height"; to: shellRoot.targetHeight; spring: 3.5; damping: 0.38; mass: 0.85; epsilon: 0.25 }
        NumberAnimation { target: card; property: "radius"; to: 16; duration: 200; easing.type: Easing.OutCubic }
        NumberAnimation { target: cardBtnContent; property: "opacity"; to: 0.0; duration: 100; easing.type: Easing.OutCubic }
        NumberAnimation { target: modalBgGroup; property: "opacity"; to: 1.0; duration: 200; easing.type: Easing.OutCubic }

        SequentialAnimation {
            PauseAnimation { duration: 60 }
            NumberAnimation { target: modalContentLayout; property: "opacity"; to: 1.0; duration: 160; easing.type: Easing.OutCubic }
        }
    }

    ParallelAnimation {
        id: closeCardAnim

        NumberAnimation { target: modalContentLayout; property: "opacity"; to: 0.0; duration: 80; easing.type: Easing.OutCubic }
        NumberAnimation { target: modalBgGroup; property: "opacity"; to: 0.0; duration: 200; easing.type: Easing.OutCubic }

        SpringAnimation { target: card; property: "x"; to: shellRoot.originRect.x; spring: 3.5; damping: 0.38; mass: 0.85; epsilon: 0.25 }
        SpringAnimation { target: card; property: "y"; to: shellRoot.originRect.y; spring: 3.5; damping: 0.38; mass: 0.85; epsilon: 0.25 }
        SpringAnimation { target: card; property: "width"; to: (shellRoot.originRect.width > 0 ? shellRoot.originRect.width : 38); spring: 3.5; damping: 0.38; mass: 0.85; epsilon: 0.25 }
        SpringAnimation { target: card; property: "height"; to: (shellRoot.originRect.height > 0 ? shellRoot.originRect.height : 38); spring: 3.5; damping: 0.38; mass: 0.85; epsilon: 0.25 }
        NumberAnimation { target: card; property: "radius"; to: 8; duration: 180; easing.type: Easing.OutCubic }

        SequentialAnimation {
            PauseAnimation { duration: 60 }
            NumberAnimation { target: cardBtnContent; property: "opacity"; to: 1.0; duration: 130; easing.type: Easing.OutCubic }
        }

        onFinished: {
            card.x = shellRoot.originRect.x;
            card.y = shellRoot.originRect.y;
            card.width = (shellRoot.originRect.width > 0 ? shellRoot.originRect.width : 38);
            card.height = (shellRoot.originRect.height > 0 ? shellRoot.originRect.height : 38);
            card.radius = 8;
            shellRoot.isOpen = false;
            shellRoot.isClosing = false;
            shellRoot._releaseOrigin();
            shellRoot.closed();
        }
    }

    ParallelAnimation {
        id: fadeOpenAnim
        NumberAnimation { target: modalBgGroup; property: "opacity"; to: 1.0; duration: 150; easing.type: Easing.OutCubic }
        NumberAnimation { target: modalContentLayout; property: "opacity"; to: 1.0; duration: 150; easing.type: Easing.OutCubic }
    }

    ParallelAnimation {
        id: fadeCloseAnim
        NumberAnimation { target: modalBgGroup; property: "opacity"; to: 0.0; duration: 120; easing.type: Easing.OutCubic }
        NumberAnimation { target: modalContentLayout; property: "opacity"; to: 0.0; duration: 120; easing.type: Easing.OutCubic }
        onFinished: {
            shellRoot.isOpen = false;
            shellRoot.isClosing = false;
            shellRoot._releaseOrigin();
            shellRoot.closed();
        }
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

        layer.enabled: (modalBgGroup.opacity > 0.005) && !GamemodeService.gamemodeActive
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Qt.rgba(0, 0, 0, 0.35 * modalBgGroup.opacity)
            shadowBlur: 0.55
            shadowVerticalOffset: 6
            shadowHorizontalOffset: 0
        }

        // Único botón morfable (reemplaza visualmente al botón origen mientras está desprendido)
        Rectangle {
            id: cardBtnBg
            anchors.fill: parent
            radius: card.radius
            readonly property real _h: shellRoot._originColor.hsvHue >= 0 ? shellRoot._originColor.hsvHue : 0.0
            readonly property real _s: shellRoot._originColor.hsvSaturation
            readonly property real _v: shellRoot._originColor.hsvValue
            color: Qt.hsva(_h, _s, _v, shellRoot._originSubtle ? 0.12 : 0.28)
            border.width: shellRoot._originSubtle ? 1 : 0
            border.color: shellRoot._originSubtle
                ? Qt.hsva(_h, Math.min(1, _s * 0.7), _v, 0.22)
                : "transparent"
            visible: shellRoot.isFromButton && opacity > 0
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
            visible: shellRoot.isFromButton && opacity > 0 && (shellRoot._originIconSource !== "" || shellRoot._originText !== "")
            opacity: 0.0
            z: 10
            clip: true

            readonly property real _h: shellRoot._originColor.hsvHue >= 0 ? shellRoot._originColor.hsvHue : 0.0
            readonly property color _btnTextColor: shellRoot._originSubtle
                ? Qt.hsva(_h, Math.min(1, shellRoot._originColor.hsvSaturation * 0.72), Math.min(1, Math.max(0.84, shellRoot._originColor.hsvValue + 0.16)), 0.96)
                : shellRoot._originColor

            RowLayout {
                anchors.centerIn: parent
                spacing: 5

                Image {
                    visible: shellRoot._originIconSource !== ""
                    width: 13
                    height: 13
                    sourceSize: Qt.size(13, 13)
                    source: shellRoot._originIconSource
                    layer.enabled: visible
                    layer.effect: MultiEffect {
                        colorization: 1.0
                        colorizationColor: cardBtnContent._btnTextColor
                    }
                }

                Text {
                    visible: shellRoot._originText !== ""
                    text: shellRoot._originText
                    color: cardBtnContent._btnTextColor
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
