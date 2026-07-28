// Services/ScrollIndicatorOverlay.qml — Indicadores flotantes táctiles/visuales de dirección de scroll con blur y scroll suave.

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import ".."

Item {
    id: root
    property var target: null
    property real scrollStep: 160
    property bool enabled: Theme.showScrollIndicators

    // Detección automática del Flickable (soporta ser hijo directo de Flickable o de contentItem)
    readonly property Flickable flickable: {
        if (target && target.contentY !== undefined && target.contentHeight !== undefined) return target;
        if (parent && parent.contentY !== undefined && parent.contentHeight !== undefined) return parent;
        if (parent && parent.parent && parent.parent.contentY !== undefined && parent.parent.contentHeight !== undefined) return parent.parent;
        return null;
    }

    z: 9999
    visible: enabled && flickable !== null && (canScrollUp || canScrollDown)

    readonly property bool canScrollUp: flickable !== null && flickable.contentY > 5
    readonly property bool canScrollDown: flickable !== null && (flickable.contentY + flickable.height < flickable.contentHeight - 5)

    // ── Animador de Scroll Suave ──────────────────────────────────────────────
    NumberAnimation {
        id: smoothScrollAnim
        target: root.flickable
        property: "contentY"
        duration: 220
        easing.type: Easing.OutCubic
    }

    function doScroll(delta) {
        if (!flickable) return;
        var targetY = Math.max(0, Math.min(flickable.contentHeight - flickable.height, flickable.contentY + delta));
        if (smoothScrollAnim.running) {
            smoothScrollAnim.stop();
        }
        smoothScrollAnim.from = flickable.contentY;
        smoothScrollAnim.to = targetY;
        smoothScrollAnim.start();
    }

    // ── Atajos de Teclado (RePag / AvPag) ─────────────────────────────────────
    Shortcut {
        enabled: root.enabled && root.flickable !== null && root.visible
        sequence: "PageUp"
        onActivated: root.doScroll(-Math.max(root.scrollStep, root.flickable.height * 0.75))
    }

    Shortcut {
        enabled: root.enabled && root.flickable !== null && root.visible
        sequence: "PageDown"
        onActivated: root.doScroll(Math.max(root.scrollStep, root.flickable.height * 0.75))
    }

    // ── Indicador Superior (Top) ──────────────────────────────────────────────
    Rectangle {
        id: topPill
        z: 10000
        width: 38
        height: 22
        radius: 11
        x: flickable ? (flickable.width - width) / 2 : 0
        y: flickable ? flickable.contentY + 8 : 8

        color: (GamemodeService.gamemodeActive || !HyprlandConfig.blurEnabled)
            ? Qt.hsva(Theme.background.hsvHue, Theme.background.hsvSaturation, Theme.background.hsvValue, 0.85)
            : Qt.hsva(Theme.background.hsvHue, Theme.background.hsvSaturation, Theme.background.hsvValue, 0.50)

        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.20)
        border.width: 1
        visible: root.canScrollUp
        opacity: visible ? 1.0 : 0.0

        // Backdrop Blur estilo anime
        layer.enabled: Theme.animationsEnabled && HyprlandConfig.blurEnabled
        layer.smooth: true
        layer.effect: MultiEffect {
            blurEnabled: HyprlandConfig.blurEnabled && Theme.animationsEnabled
            blur: 1.0
            blurMax: HyprlandConfig.quickshellBlurMax
        }

        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 150 }
        }

        Image {
            anchors.centerIn: parent
            width: 14
            height: 14
            sourceSize: Qt.size(14, 14)
            source: Theme.iconsPath + "chevron-down.svg"
            rotation: 180
            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: Theme.text
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.doScroll(-root.scrollStep)
        }
    }

    // ── Indicador Inferior (Bottom) ───────────────────────────────────────────
    Rectangle {
        id: bottomPill
        z: 10000
        width: 38
        height: 22
        radius: 11
        x: flickable ? (flickable.width - width) / 2 : 0
        y: flickable ? flickable.contentY + flickable.height - height - 8 : 0

        color: (GamemodeService.gamemodeActive || !HyprlandConfig.blurEnabled)
            ? Qt.hsva(Theme.background.hsvHue, Theme.background.hsvSaturation, Theme.background.hsvValue, 0.85)
            : Qt.hsva(Theme.background.hsvHue, Theme.background.hsvSaturation, Theme.background.hsvValue, 0.50)

        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.20)
        border.width: 1
        visible: root.canScrollDown
        opacity: visible ? 1.0 : 0.0

        // Backdrop Blur estilo anime
        layer.enabled: Theme.animationsEnabled && HyprlandConfig.blurEnabled
        layer.smooth: true
        layer.effect: MultiEffect {
            blurEnabled: HyprlandConfig.blurEnabled && Theme.animationsEnabled
            blur: 1.0
            blurMax: HyprlandConfig.quickshellBlurMax
        }

        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 150 }
        }

        Image {
            anchors.centerIn: parent
            width: 14
            height: 14
            sourceSize: Qt.size(14, 14)
            source: Theme.iconsPath + "chevron-down.svg"
            rotation: 0
            layer.enabled: true
            layer.effect: MultiEffect {
                colorization: 1.0
                colorizationColor: Theme.text
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.doScroll(root.scrollStep)
        }
    }
}
