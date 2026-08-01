// ─────────────────────────────────────────────────────────────────────────────
// MorphingCard.qml — Componente genérico y reutilizable de tarjeta morphing/expandible
// ─────────────────────────────────────────────────────────────────────────────

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import "../../.."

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
            NumberAnimation { target: root; property: "x"; to: 16; duration: 280; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "y"; to: 16; duration: 280; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "width"; to: root.expandedWidth; duration: 280; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "height"; to: root.expandedHeight; duration: 280; easing.type: Easing.OutCubic }
        }
    }

    SequentialAnimation {
        id: closeAnim
        ParallelAnimation {
            NumberAnimation { target: root; property: "x"; to: root.sourceGeom.x; duration: 240; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "y"; to: root.sourceGeom.y; duration: 240; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "width"; to: root.sourceGeom.width; duration: 240; easing.type: Easing.OutCubic }
            NumberAnimation { target: root; property: "height"; to: root.sourceGeom.height; duration: 240; easing.type: Easing.OutCubic }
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
