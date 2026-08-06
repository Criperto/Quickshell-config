// ─────────────────────────────────────────────────────────────────────────────
// MorphingCard.qml — Componente genérico y reutilizable de tarjeta morphing/expandible
// ─────────────────────────────────────────────────────────────────────────────

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import quickshell 1.0
Item {
    id: root

    property bool isOpen: false
    property var sourceGeom: ({ x: 0, y: 0, width: 0, height: 0 })
    property color activeColor: Qt.rgba(0, 0, 0, 0)
    property color contentTextColor: Qt.rgba(1, 1, 1, 1)
    property real expandedWidth: 300
    property real expandedHeight: 400
    property Component contentComponent: null

    signal closeRequested()

    x: sourceGeom.x || 0
    y: sourceGeom.y || 0
    width: sourceGeom.width || 0
    height: sourceGeom.height || 0

    visible: isOpen || openAnim.running || closeAnim.running

    Rectangle {
        id: bgCard
        anchors.fill: parent
        radius: root.isOpen ? 22 : 14
        color: root.activeColor

        Behavior on radius {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
        }

        Behavior on color {
            enabled: Theme.animationsEnabled
            ColorAnimation { duration: 250 }
        }
    }

    Loader {
        id: contentLoader
        anchors.fill: parent
        anchors.margins: 14
        opacity: root.isOpen ? 1.0 : 0.0
        visible: opacity > 0
        sourceComponent: root.contentComponent

        Behavior on opacity {
            enabled: Theme.animationsEnabled
            NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
        }
    }

    SequentialAnimation {
        id: openAnim
        ParallelAnimation {
            SpringAnimation { target: root; property: "x"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: root; property: "y"; to: 16; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: root; property: "width"; to: root.expandedWidth; spring: 5.5; damping: 0.42; epsilon: 0.25 }
            SpringAnimation { target: root; property: "height"; to: root.expandedHeight; spring: 5.5; damping: 0.42; epsilon: 0.25 }
        }
    }

    SequentialAnimation {
        id: closeAnim
        ParallelAnimation {
            SpringAnimation { target: root; property: "x"; to: root.sourceGeom.x; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: root; property: "y"; to: root.sourceGeom.y; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: root; property: "width"; to: root.sourceGeom.width; spring: 6.0; damping: 0.45; epsilon: 0.08 }
            SpringAnimation { target: root; property: "height"; to: root.sourceGeom.height; spring: 6.0; damping: 0.45; epsilon: 0.08 }
        }
        ScriptAction {
            script: root.isOpen = false
        }
    }

    function openMenu() {
        if (isOpen) return
        isOpen = true
        closeAnim.stop()
        openAnim.restart()
    }

    function closeMenu() {
        if (!isOpen) return
        openAnim.stop()
        closeAnim.restart()
    }
}
