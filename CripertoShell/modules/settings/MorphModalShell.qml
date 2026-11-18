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

    property Item backgroundSourceItem: null
    property Item originButtonItem: null
    property var contextMenu: null
    property real maxModalWidth: 500
    property real maxModalHeight: 500
    property string originIconName: ""
    property rect originRect: Qt.rect(0, 0, 40, 40)

    default property alias modalContent: contentContainer.data

    signal closed()

    readonly property real targetWidth: Math.max(240, Math.min(shellRoot.width - 36, shellRoot.maxModalWidth))
    readonly property real targetHeight: Math.max(200, Math.min(shellRoot.height - 36, shellRoot.maxModalHeight))

    anchors.fill: parent
    z: 100
    visible: isOpen || isClosing || opacity > 0
    opacity: (isOpen || isClosing) ? 1.0 : 0.0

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

        shellRoot.originButtonItem = originItem || null;
        var rect = _measureOriginRect(originItem);
        if (rect) {
            originRect = rect;
            isFromButton = true;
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
            originButtonItem = null;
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
            shellRoot.originButtonItem = null;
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
            shellRoot.originButtonItem = null;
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

    // Fondo completamente transparente (el blur fuerte se aplica al contenido subyacente, sin oscurecer)
    Rectangle {
        id: backdrop
        anchors.fill: parent
        color: "transparent"
        visible: shellRoot.isOpen || shellRoot.isClosing

        MouseArea {
            anchors.fill: parent
            enabled: shellRoot.isOpen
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

        // Apariencia del botón origen durante la transición de morfismo
        Rectangle {
            id: cardBtnBg
            anchors.fill: parent
            radius: card.radius
            color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.28)
            border.color: Qt.hsva(Theme.accent.hsvHue, Theme.accent.hsvSaturation, Theme.accent.hsvValue, 0.35)
            border.width: 1
            visible: shellRoot.isFromButton && opacity > 0
            opacity: 1.0 - modalBgGroup.opacity
        }

        // Frosted glass y superficie tintada translúcida (sin oscurecimiento)
        Item {
            id: modalBgGroup
            anchors.fill: parent
            opacity: 0.0

            Item {
                id: blurMaskItem
                anchors.fill: parent
                layer.enabled: card.radius > 0 && cardBlurContainer.visible
                visible: false

                Rectangle {
                    anchors.fill: parent
                    radius: card.radius
                    color: "black"
                }
            }

            Item {
                id: cardBlurContainer
                anchors.fill: parent
                clip: true
                visible: (shellRoot.isOpen || shellRoot.isClosing)
                    && HyprlandConfig.blurEnabled
                    && !GamemodeService.gamemodeActive
                    && shellRoot.backgroundSourceItem !== null

                layer.enabled: card.radius > 0 && visible
                layer.smooth: true
                layer.effect: MultiEffect {
                    autoPaddingEnabled: false
                    maskEnabled: card.radius > 0
                    maskSource: blurMaskItem
                }

                readonly property real blurPadding: 96
                readonly property real bgW: shellRoot.backgroundSourceItem ? shellRoot.backgroundSourceItem.width : shellRoot.width
                readonly property real bgH: shellRoot.backgroundSourceItem ? shellRoot.backgroundSourceItem.height : shellRoot.height

                readonly property real padLeft: Math.min(blurPadding, Math.max(0, card.x))
                readonly property real padTop: Math.min(blurPadding, Math.max(0, card.y))
                readonly property real padRight: Math.min(blurPadding, Math.max(0, bgW - (card.x + card.width)))
                readonly property real padBottom: Math.min(blurPadding, Math.max(0, bgH - (card.y + card.height)))

                readonly property real sampleX: Math.round(Math.max(0, card.x - padLeft))
                readonly property real sampleY: Math.round(Math.max(0, card.y - padTop))
                readonly property real sampleW: Math.round(Math.max(1, Math.min(bgW - sampleX, card.width + padLeft + padRight)))
                readonly property real sampleH: Math.round(Math.max(1, Math.min(bgH - sampleY, card.height + padTop + padBottom)))

                ShaderEffectSource {
                    id: cardBlurSrc
                    x: -Math.round(card.x - cardBlurContainer.sampleX)
                    y: -Math.round(card.y - cardBlurContainer.sampleY)
                    width: cardBlurContainer.sampleW
                    height: cardBlurContainer.sampleH

                    sourceItem: shellRoot.backgroundSourceItem
                    sourceRect: Qt.rect(cardBlurContainer.sampleX, cardBlurContainer.sampleY, cardBlurContainer.sampleW, cardBlurContainer.sampleH)
                    live: (shellRoot.isOpen || shellRoot.isClosing) && Theme.animationsEnabled && !GamemodeService.gamemodeActive
                    hideSource: false
                    layer.enabled: parent.visible
                    layer.smooth: true
                    layer.effect: MultiEffect {
                        autoPaddingEnabled: false
                        blurEnabled: HyprlandConfig.blurEnabled && !GamemodeService.gamemodeActive
                        blur: 1.0
                        blurMax: Math.max(96, HyprlandConfig.quickshellBlurMax)
                        saturation: 0.15
                    }
                }
            }

            // Superficie translúcida luminosa (sin velo oscuro)
            Rectangle {
                id: cardBgTint
                anchors.fill: parent
                radius: card.radius
                color: Qt.hsva(
                    Theme.surface.hsvHue >= 0 ? Theme.surface.hsvHue : 0.0,
                    Math.min(1, Theme.surface.hsvSaturation),
                    Math.min(1, Theme.surface.hsvValue + 0.04),
                    (!GamemodeService.gamemodeActive && shellRoot.backgroundSourceItem !== null)
                        ? 0.56
                        : (GamemodeService.gamemodeActive ? 0.96 : 0.78)
                )
                border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.16)
                border.width: 1
            }
        }

        // Contenido del botón origen durante el morph
        Item {
            id: cardBtnContent
            anchors.centerIn: parent
            width: Math.min(parent.width, (shellRoot.originRect.width > 0) ? shellRoot.originRect.width : 38)
            height: Math.min(parent.height, (shellRoot.originRect.height > 0) ? shellRoot.originRect.height : 38)
            visible: shellRoot.isFromButton && opacity > 0 && shellRoot.originIconName !== ""
            opacity: 0.0
            z: 10
            clip: true

            Image {
                anchors.centerIn: parent
                width: 14
                height: 14
                source: shellRoot.originIconName !== "" ? (Theme.iconsPath + shellRoot.originIconName) : ""
                sourceSize: Qt.size(14, 14)
                layer.enabled: true
                layer.effect: MultiEffect {
                    colorization: 1.0
                    colorizationColor: Theme.accent
                }
            }
        }

        // Captura clicks dentro de la tarjeta para evitar cerrar al clickear dentro
        MouseArea {
            anchors.fill: parent
            enabled: shellRoot.isOpen
            acceptedButtons: Qt.AllButtons
            onClicked: {}
            onWheel: (wheel) => { wheel.accepted = true; }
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
