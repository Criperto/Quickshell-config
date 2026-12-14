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
    property bool isTestActive: false

    IpcHandler {
        target: "lockscreen"

        function lock(): string {
            if (root.isLocked) return "already_locked"
            if (root.isTestActive) root.closeTest()
            root.isLocked = true
            lockContext.resetForNewLock()
            return "locked"
        }

        function test(): string {
            if (root.isLocked) return "locked"
            if (root.isTestActive) return "already_testing"
            root.isTestActive = true
            testContext.resetForNewLock()
            return "testing"
        }

        function closeTest(): string {
            root.closeTest()
            return "closed"
        }

        function isLocked(): bool {
            return root.isLocked
        }

        function benchmark(): string {
            return LockBenchmark.getLogsText()
        }
    }

    function closeTest() {
        if (!root.isTestActive) return
        root.isTestActive = false
        testContext.currentText = ""
        LockActions.cancelAll()
        LockStateStore.reset()
    }

    Binding {
        target: LockEnv
        property: "lockActive"
        value: root.isLocked || root.isTestActive
    }

    Binding {
        target: LockClock
        property: "active"
        value: (root.isLocked || root.isTestActive) && LockEnv.animationsAllowed && LockEnv.needsContinuousClock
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

    LockContext {
        id: testContext
        testMode: true
        active: root.isTestActive

        onUnlocked: {
            LockBenchmark.log("Unlock", "Test overlay unlocked successfully (Embedded) - Closing test overlay")
            root.closeTest()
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
        activeScreen: root.isTestActive ? testContext.activeScreen : lockContext.activeScreen
        enabled: true
    }

    WlSessionLock {
        id: lock
        locked: root.isLocked

        WlSessionLockSurface {
            id: lockSurfaceWindow
            color: (typeof HyprlandConfig !== "undefined" && HyprlandConfig.sessionLockXray) ? "transparent" : "black"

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

    // Modo Test instantáneo residente (usa normalState y componentes ya cargados en RAM)
    Variants {
        model: root.isTestActive ? Quickshell.screens : []

        PanelWindow {
            id: testWindow
            required property ShellScreen modelData
            screen: modelData

            focusable: true
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            WlrLayershell.namespace: "qs-lock-test"
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"

            contentItem {
                focus: true
                Keys.forwardTo: [testSurface]
                Component.onCompleted: {
                    testSurface.forceActiveFocus()
                }
            }

            LockSurface {
                id: testSurface
                anchors.fill: parent
                context: testContext
                screen: testWindow.screen
                targetScreenName: testWindow.modelData ? testWindow.modelData.name : ""
                editorState: normalState
                isEditMode: false
                isTestMode: true
                closeWithSignalOnly: true
                windowRef: testWindow
                focus: true
                onTestCloseRequested: root.closeTest()
            }
        }
    }
}
