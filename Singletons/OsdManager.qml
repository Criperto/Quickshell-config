pragma Singleton
import Quickshell
import QtQuick
import ".."

Singleton {
    id: root

    // "volume" | "brightness" | ""
    property string active: ""

    Timer {
        id: hideTimer
        interval: AudioConfig.osdDuration
        onTriggered: root.active = ""
    }

    function show(name) {
        if (name === "volume" && !AudioConfig.osdEnabled) return
        active = name
        hideTimer.restart()
    }
}
