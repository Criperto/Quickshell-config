// Services/ScrollIndicatorOverlay.qml — Indicadores flotantes táctiles/visuales de dirección de scroll.

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import ".."

Item {
    id: root
    property var target: parent
    property real scrollStep: 140
    property bool enabled: Theme.showScrollIndicators

    anchors.fill: target ? target : undefined
    z: 999
    visible: enabled && target !== null && (canScrollUp || canScrollDown)

    readonly property bool canScrollUp: target && target.contentY > 5
    readonly property bool canScrollDown: target && (target.contentY + target.height < target.contentHeight - 5)

    // ── Indicador Superior (Top) ──────────────────────────────────────────────
    Rectangle {
        id: topPill
        anchors.top: parent.top
        anchors.topMargin: 6
        anchors.horizontalCenter: parent.horizontalCenter
        z: 1000
        width: 32
        height: 20
        radius: 10
        color: Qt.hsva(Theme.background.hsvHue, Theme.background.hsvSaturation, Theme.background.hsvValue, 0.50)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
        border.width: 1
        visible: root.canScrollUp
        opacity: visible ? 1.0 : 0.0

        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 150 }
        }

        Image {
            anchors.centerIn: parent
            width: 12
            height: 12
            sourceSize: Qt.size(12, 12)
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
            onClicked: {
                if (root.target) {
                    root.target.contentY = Math.max(0, root.target.contentY - root.scrollStep)
                }
            }
        }
    }

    // ── Indicador Inferior (Bottom) ───────────────────────────────────────────
    Rectangle {
        id: bottomPill
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 6
        anchors.horizontalCenter: parent.horizontalCenter
        z: 1000
        width: 32
        height: 20
        radius: 10
        color: Qt.hsva(Theme.background.hsvHue, Theme.background.hsvSaturation, Theme.background.hsvValue, 0.50)
        border.color: Qt.hsva(Theme.text.hsvHue, Theme.text.hsvSaturation, Theme.text.hsvValue, 0.15)
        border.width: 1
        visible: root.canScrollDown
        opacity: visible ? 1.0 : 0.0

        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 150 }
        }

        Image {
            anchors.centerIn: parent
            width: 12
            height: 12
            sourceSize: Qt.size(12, 12)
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
            onClicked: {
                if (root.target) {
                    root.target.contentY = Math.min(root.target.contentHeight - root.target.height, root.target.contentY + root.scrollStep)
                }
            }
        }
    }
}
