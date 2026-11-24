import QtQuick
import CripertoShell 1.0

// BellSwingAnim.qml — Balanceo de campana desde pivote superior central al apagar DND.
Item {
    id: swingRoot

    visible: false
    width: 0
    height: 0

    property bool watchDndOff: false
    property real swingAngle: 0
    property bool _prevDnd: NotificationStore.doNotDisturb

    onWatchDndOffChanged: {
        _prevDnd = NotificationStore.doNotDisturb;
        if (!watchDndOff) {
            swingSeq.stop();
            swingAngle = 0;
        }
    }

    Connections {
        target: NotificationStore
        function onDoNotDisturbChanged() {
            var nowDnd = NotificationStore.doNotDisturb;
            var wasDnd = swingRoot._prevDnd;
            swingRoot._prevDnd = nowDnd;
            if (swingRoot.watchDndOff && wasDnd && !nowDnd && Theme.animationsEnabled && !GamemodeService.gamemodeActive) {
                swingSeq.restart();
            } else if (nowDnd || !Theme.animationsEnabled || GamemodeService.gamemodeActive) {
                swingSeq.stop();
                swingRoot.swingAngle = 0;
            }
        }
    }

    Connections {
        target: GamemodeService
        function onGamemodeActiveChanged() {
            if (GamemodeService.gamemodeActive) {
                swingSeq.stop();
                swingRoot.swingAngle = 0;
            }
        }
    }

    Component.onDestruction: {
        swingSeq.stop();
        swingAngle = 0;
    }

    SequentialAnimation {
        id: swingSeq
        PropertyAction { target: swingRoot; property: "swingAngle"; value: 0 }
        NumberAnimation { target: swingRoot; property: "swingAngle"; to: 24; duration: 65; easing.type: Easing.OutQuad }
        NumberAnimation { target: swingRoot; property: "swingAngle"; to: -21; duration: 105; easing.type: Easing.InOutSine }
        NumberAnimation { target: swingRoot; property: "swingAngle"; to: 15; duration: 95; easing.type: Easing.InOutSine }
        NumberAnimation { target: swingRoot; property: "swingAngle"; to: -9; duration: 85; easing.type: Easing.InOutSine }
        NumberAnimation { target: swingRoot; property: "swingAngle"; to: 4; duration: 70; easing.type: Easing.InOutSine }
        NumberAnimation { target: swingRoot; property: "swingAngle"; to: 0; duration: 60; easing.type: Easing.OutCubic }
    }
}
