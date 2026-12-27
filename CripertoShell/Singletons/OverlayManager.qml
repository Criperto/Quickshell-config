// OverlayManager.qml — Coordinador central de exclusión mutua y prioridades para overlays layer-shell.
// Single Source of Truth (SSOT) en RAM: reemplaza lockfiles/inotifywait entre componentes embebidos.

pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: root

    // Niveles de prioridad (tiers)
    readonly property int tierEphemeral:   10  // Popups de hover/menú contextual (DockItemPreview, DockStackPopup, ContextMenu)
    readonly property int tierInteractive: 40  // Overlays exclusivos mutuos
    readonly property int tierSystem:      80  // Transaccionales / críticos (polkit, sudoask, slurp, sharepicker, display-confirm, welcome, lockscreen-test)
    readonly property int tierSecurity:   100  // Lockscreen real (WlSessionLock)

    // Estado reactivo (SSOT)
    property var _activeIds: ({})       // id -> true (permite pares compatibles simultáneos)
    property var _registry: ({})        // id -> { closeFn: fn(immediate), tier: int }
    property var _blockers: ({})        // id -> tier
    property int _highestBlockerTier: 0
    property var _authQueue: []         // Cola FIFO visual para auth dialogs ("polkit", "sudoask")
    property string activeAuthId: ""

    // Pares de overlays interactivos que no se solapan y pueden permanecer abiertos a la vez
    readonly property var _compatiblePairs: ({
        "launcher": ["sidepanel"]
    })

    // Overlays de pantalla completa o con backdrop oscuro que difieren los toasts de NotificationOsd
    readonly property var _notifSuppressors: ({
        "game_overlay": true,
        "wallpaper_selector": true,
        "wlogout": true,
        "lockscreen": true,
        "lockscreen-test": true,
        "welcome": true,
        "slurp": true,
        "polkit": true,
        "sudoask": true,
        "display-confirm": true,
        "dependency_dialog": true
    })

    readonly property bool isLocked: (_blockers["lockscreen"] || 0) >= tierSecurity
    readonly property bool hasSystemBlocker: _highestBlockerTier >= tierSystem
    readonly property bool suppressesNotifications: {
        for (var aId in root._activeIds) {
            if (root._notifSuppressors[aId]) return true;
        }
        for (var bId in root._blockers) {
            if (root._notifSuppressors[bId]) return true;
        }
        return false;
    }

    // Señal para cerrar popups efímeros (DockItemPreview, DockStackPopup, ContextMenu)
    signal ephemeralsCloseRequested(string reasonId)

    function areCompatible(idA, idB): bool {
        if (!idA || !idB) return false;
        if (idA === idB) return true;
        var listA = root._compatiblePairs[idA];
        if (listA && listA.indexOf(idB) !== -1) return true;
        var listB = root._compatiblePairs[idB];
        if (listB && listB.indexOf(idA) !== -1) return true;
        return false;
    }

    function register(id, closeFn, tier) {
        if (!id || typeof closeFn !== "function") return;
        var next = Object.assign({}, root._registry);
        next[id] = { closeFn: closeFn, tier: (tier !== undefined ? tier : root.tierInteractive) };
        root._registry = next;
    }

    function unregister(id) {
        if (!id) return;
        if (root._registry[id]) {
            var next = Object.assign({}, root._registry);
            delete next[id];
            root._registry = next;
        }
        root.release(id);
        if (root._blockers[id] !== undefined) {
            root.releaseBlocker(id);
        }
    }

    function _recomputeHighestBlocker() {
        var maxT = 0;
        for (var k in root._blockers) {
            var t = root._blockers[k] || 0;
            if (t > maxT) maxT = t;
        }
        if (root._highestBlockerTier !== maxT) {
            root._highestBlockerTier = maxT;
        }
    }

    function _safeCloseEntry(id, immediate) {
        var entry = root._registry[id];
        if (!entry || typeof entry.closeFn !== "function") return;
        try {
            entry.closeFn(Boolean(immediate));
        } catch (e) {
            console.warn("[OverlayManager] closeFn failed for", id, e);
        }
    }

    function isBlockerActive(id): bool {
        return Boolean(id && root._blockers[id] !== undefined);
    }

    function canOpen(id, tier): bool {
        var t = (tier !== undefined) ? tier : root.tierInteractive;
        if (t >= root.tierSecurity) return true;
        if (root.isLocked) return false;
        if (t < root.tierSystem && root._highestBlockerTier >= root.tierSystem) return false;
        return true;
    }

    // Solicita apertura para un overlay Interactive (o superior).
    // Cierra solo los overlays activos incompatibles; devuelve false si hay un blocker superior.
    function requestOpen(id, immediateCloseOthers): bool {
        if (!id) return false;
        var entry = root._registry[id];
        var myTier = (entry && entry.tier !== undefined) ? entry.tier : root.tierInteractive;
        if (!root.canOpen(id, myTier)) {
            return false;
        }

        var toClose = [];
        var nextActive = Object.assign({}, root._activeIds);
        for (var activeKey in root._activeIds) {
            if (activeKey !== id && !root.areCompatible(id, activeKey)) {
                toClose.push(activeKey);
                delete nextActive[activeKey];
            }
        }
        nextActive[id] = true;
        // Actualizar SSOT antes de cerrar los salientes para que sus release() sean no-op seguros
        root._activeIds = nextActive;

        var useImmediate = (immediateCloseOthers !== undefined) ? Boolean(immediateCloseOthers) : true;
        for (var i = 0; i < toClose.length; i++) {
            root._safeCloseEntry(toClose[i], useImmediate);
        }
        root.ephemeralsCloseRequested(id);
        return true;
    }

    // Libera el overlay si está en el conjunto activo (no-op seguro en re-entradas)
    function release(id) {
        if (!id || !root._activeIds[id]) return;
        var next = Object.assign({}, root._activeIds);
        delete next[id];
        root._activeIds = next;
    }

    // Adquiere un bloqueo de prioridad System/Security y cierra overlays Interactive activos.
    // keepActiveId permite preservar el host compartido (ej. "overview" al transicionar a "sharepicker").
    // preserveAll mantiene abiertos los overlays y popups efímeros actuales (ej. "slurp" para capturarlos).
    function acquireBlocker(id, tier, keepActiveId, preserveAll) {
        if (!id) return;
        var t = (tier !== undefined) ? tier : root.tierSystem;
        var next = Object.assign({}, root._blockers);
        next[id] = t;
        root._blockers = next;
        root._recomputeHighestBlocker();

        if (preserveAll) return;

        var toClose = [];
        var nextActive = Object.assign({}, root._activeIds);
        for (var activeKey in root._activeIds) {
            if (activeKey !== keepActiveId && activeKey !== id) {
                toClose.push(activeKey);
                delete nextActive[activeKey];
            }
        }
        if (toClose.length > 0) {
            root._activeIds = nextActive;
            for (var i = 0; i < toClose.length; i++) {
                root._safeCloseEntry(toClose[i], true);
            }
        }
        // Si es lockscreen (tierSecurity), cancelar también blockers cancelables (ej. slurp, sharepicker)
        if (t >= root.tierSecurity) {
            for (var bId in root._blockers) {
                if (bId !== id && root._registry[bId] && root._registry[bId].tier < root.tierSecurity) {
                    root._safeCloseEntry(bId, true);
                }
            }
        }
        root.ephemeralsCloseRequested(id);
    }

    function releaseBlocker(id) {
        if (!id || root._blockers[id] === undefined) return;
        var next = Object.assign({}, root._blockers);
        delete next[id];
        root._blockers = next;
        root._recomputeHighestBlocker();
        root.leaveAuthQueue(id);
    }

    // Cola FIFO de presentación visual para AuthDialogShell ("polkit" / "sudoask")
    // Evita dos backdrops exclusivos superpuestos sin cancelar ninguna solicitud de autenticación.
    function enterAuthQueue(id) {
        if (!id) return;
        var q = root._authQueue.slice();
        if (q.indexOf(id) === -1) {
            q.push(id);
            root._authQueue = q;
        }
        var nextAuth = q.length > 0 ? q[0] : "";
        if (root.activeAuthId !== nextAuth) root.activeAuthId = nextAuth;
    }

    function leaveAuthQueue(id) {
        if (!id) return;
        var idx = root._authQueue.indexOf(id);
        if (idx === -1) return;
        var q = root._authQueue.slice();
        q.splice(idx, 1);
        root._authQueue = q;
        var nextAuth = q.length > 0 ? q[0] : "";
        if (root.activeAuthId !== nextAuth) root.activeAuthId = nextAuth;
    }
}
