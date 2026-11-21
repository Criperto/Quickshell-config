import QtQuick
import Quickshell
import CripertoShell 1.0

Item {
    id: root

    property bool active: false
    property ShellScreen targetScreen: null
    property ShellScreen pendingTargetScreen: null
    property real monitorOpacity: 1.0
    property var searchInputItem: null
    property var resultsListItem: null

    readonly property bool migrating: migrateTimer.running || remapTimer.running

    signal hideForMigrate()
    signal showAfterMigrate()

    function resolveFocusedScreen(): ShellScreen {
        return HyprlandEvents.resolveFocusedScreen()
    }

    function isDifferentMonitor(focused: ShellScreen): bool {
        if (!focused || !root.targetScreen) return false
        if (Quickshell.screens && Quickshell.screens.length <= 1) return false
        return focused.name !== root.targetScreen.name
    }

    function migrateToMonitor(screen: ShellScreen) {
        if (!screen) return
        root.pendingTargetScreen = screen
        root.monitorOpacity = 0.0
        migrateTimer.restart()
    }

    function stopMigration() {
        migrateTimer.stop()
        remapTimer.stop()
    }

    Timer {
        id: migrateTimer
        interval: 100
        repeat: false
        onTriggered: {
            root.hideForMigrate()
            root.targetScreen = root.pendingTargetScreen
            root.pendingTargetScreen = null
            remapTimer.restart()
        }
    }

    Timer {
        id: remapTimer
        interval: 35
        repeat: false
        onTriggered: {
            if (root.resultsListItem && typeof root.resultsListItem.resetMouseNav === "function") {
                root.resultsListItem.resetMouseNav()
            }
            root.showAfterMigrate()
            root.monitorOpacity = 1.0
            Qt.callLater(function() {
                if (root.searchInputItem) root.searchInputItem.forceActiveFocus()
            })
        }
    }

    Connections {
        target: HyprlandEvents
        enabled: root.active
        function onFocusedMonChanged() {
            if (root.active && !migrateTimer.running && !remapTimer.running) {
                var focused = root.resolveFocusedScreen()
                if (root.isDifferentMonitor(focused)) {
                    root.migrateToMonitor(focused)
                }
            }
        }
    }
}
