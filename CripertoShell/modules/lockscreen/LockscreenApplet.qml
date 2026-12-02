import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import CripertoShell 1.0
import "."

// LockscreenApplet.qml — Lockscreen residente embebido en CripertoShell
// Mantiene compilados los componentes y parseado el preset activo en RAM
// para bloquear la sesión en pocos milisegundos vía IPC (`lockscreen lock`),
// instanciando LockSurface únicamente mientras la sesión está bloqueada.

Scope {
    id: root

    property bool isLocked: false

    IpcHandler {
        target: "lockscreen"

        function lock(): string {
            if (root.isLocked) return "already_locked"
            root.isLocked = true
            lockContext.resetForNewLock()
            return "locked"
        }

        function isLocked(): bool {
            return root.isLocked
        }

        function benchmark(): string {
            return LockBenchmark.getLogsText()
        }
    }

    Binding {
        target: LockEnv
        property: "lockActive"
        value: root.isLocked
    }

    Binding {
        target: LockClock
        property: "active"
        value: root.isLocked && LockEnv.animationsAllowed && LockEnv.needsContinuousClock
    }

    LockContext {
        id: lockContext
        testMode: false
        active: root.isLocked

        onUnlocked: {
            LockBenchmark.log("Unlock", "Session unlocked successfully (Embedded) - Releasing WlSessionLock")
            lockContext.isDimmed = false
            if (typeof PowerManagementService !== "undefined" && PowerManagementService._dpmsOff) {
                PowerManagementService.restoreDpms()
            }
            root.isLocked = false
        }
    }

    // Monitores de inactividad exclusivos mientras la sesión está bloqueada (ext-idle-notify-v1)
    IdleMonitor {
        id: lockDimMonitor
        timeout: Math.max(1, LockscreenConfig.lockIdleDimSeconds)
        enabled: root.isLocked && LockscreenConfig.lockIdleDpmsEnabled && LockscreenConfig.lockIdleDimSeconds > 0
        respectInhibitors: true
        onIsIdleChanged: {
            lockContext.isDimmed = isIdle
        }
    }

    IdleMonitor {
        id: lockDpmsMonitor
        timeout: Math.max(5, LockscreenConfig.lockIdleDpmsSeconds)
        enabled: root.isLocked && LockscreenConfig.lockIdleDpmsEnabled && LockscreenConfig.lockIdleDpmsSeconds > 0
        respectInhibitors: true
        onIsIdleChanged: {
            if (isIdle) {
                if (typeof PowerManagementService !== "undefined") {
                    PowerManagementService.triggerDpms()
                }
            } else {
                lockContext.isDimmed = false
                if (typeof PowerManagementService !== "undefined") {
                    PowerManagementService.restoreDpms()
                }
            }
        }
    }

    LockscreenState {
        id: normalState
        activeScreen: lockContext.activeScreen
        enabled: true
    }

    WlSessionLock {
        id: lock
        locked: root.isLocked

        WlSessionLockSurface {
            id: lockSurfaceWindow
            color: "transparent"

            Loader {
                anchors.fill: parent
                active: root.isLocked && lockSurfaceWindow.screen !== null
                sourceComponent: LockSurface {
                    context: lockContext
                    screen: lockSurfaceWindow.screen
                    targetScreenName: (lockSurfaceWindow.screen && lockSurfaceWindow.screen.name) ? lockSurfaceWindow.screen.name : ""
                    editorState: normalState
                    isEditMode: false
                    isTestMode: false
                }
            }
        }
    }
}
