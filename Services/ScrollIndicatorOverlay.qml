// Services/ScrollIndicatorOverlay.qml — Indicadores flotantes táctiles/visuales de dirección de scroll.

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import ".."

Item {
    id: root
    property var target: null
    property real scrollStep: 140
    property bool enabled: Theme.showScrollIndicators

    // Detección automática del Flickable (soporta ser hijo directo de Flickable o hijo de contentItem)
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

    // ── Indicador Superior (Top) ──────────────────────────────────────────────
    Rectangle {
        id: topPill
        z: 10000
        width: 36
        height: 22
        radius: 11
        x: flickable ? (flickable.width - width) / 2 : 0
        y: flickable ? flickable.contentY + 8 : 8

        color: Qt.hsva(Theme.background.hsvHue, Theme.background.hsvSaturation, Theme.background.hsvValue, 0.75)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.25)
        border.width: 1
        visible: root.canScrollUp
        opacity: visible ? 1.0 : 0.0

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
                colorizationColor: Theme.accent
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (root.flickable) {
                    root.flickable.contentY = Math.max(0, root.flickable.contentY - root.scrollStep)
                }
            }
        }
    }

    // ── Indicador Inferior (Bottom) ───────────────────────────────────────────
    Rectangle {
        id: bottomPill
        z: 10000
        width: 36
        height: 22
        radius: 11
        x: flickable ? (flickable.width - width) / 2 : 0
        y: flickable ? flickable.contentY + flickable.height - height - 8 : 0

        color: Qt.hsva(Theme.background.hsvHue, Theme.background.hsvSaturation, Theme.background.hsvValue, 0.75)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.25)
        border.width: 1
        visible: root.canScrollDown
        opacity: visible ? 1.0 : 0.0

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
                colorizationColor: Theme.accent
            }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (root.flickable) {
                    root.flickable.contentY = Math.min(root.flickable.contentHeight - root.flickable.height, root.flickable.contentY + root.scrollStep)
                }
            }
        }
    }
}
