pragma Singleton
// NotificationStore.qml — Estado persistente de notificaciones
//
// Singleton compartido entre NotificationOsd y NotificationPopup.
// Responsabilidades:
//   • Guardar notificaciones con timestamp para el popup histórico
//   • Retener objetos D-Bus vivos para poder invocar acciones desde el popup
//     incluso después de que el OSD haya expirado
//   • Estado Do-Not-Disturb (suprime el OSD; las notifs igual se guardan)
//   • Contador de no leídas (se resetea al abrir el popup)
//   • Escuchar onClosed de D-Bus y emitir señal al OSD para que limpie su modelo
//   • Al desactivar DND: enviar notify-send con resumen de notifs perdidas
//   • Control externo de DND vía archivo ${HOME}/.local/state/quickshell-dnd (inotifywait)
//
// Ciclo de vida de un objeto D-Bus Notification en el store:
// addToStore() → tracked=true ya en NotificationOsd
//   Vive aquí hasta que:
// a) dismissNotif() → usuario descarta desde el popup → notif.dismiss()
// b) invokeAction() → usuario activa una acción → acts[i].invoke()
// c) clearAll() → usuario limpia todo → notif.dismiss() en todas
// d) onClosed externo → la app cierra su propia notif → _removeInternal()
//
// Control externo de dnd:
//   Escribir cualquiera de estos valores en ${HOME}/.local/state/quickshell-dnd:
// echo on > ${HOME}/.local/state/quickshell-dnd → activar DND
// echo off > ${HOME}/.local/state/quickshell-dnd → desactivar DND
// echo toggle > ${HOME}/.local/state/quickshell-dnd → alternar DND
//
//   El archivo es creado automáticamente al arrancar si no existe.
//   Un proceso inotifywait lo observa en tiempo real; cada vez que se escribe
//   en él se lee el contenido y se actualiza doNotDisturb en consecuencia.
//
//   Ejemplo de keybind en Hyprland:
//     bind = $mod, F10, exec, echo toggle > ${HOME}/.local/state/quickshell-dnd
import CripertoShell 1.0
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io   // Process + SplitParser (watcher DND y notify-send)
import Quickshell.Services.Notifications

Singleton {
    id: root

    // Do Not Disturb
    // Cuando es true el OSD no muestra pills; las notifs se guardan igual aquí.
    property bool doNotDisturb: false

    // Lista persistente
    // Campos de cada entrada:
    //   notifId, appName, appIcon, summary, bodyRaw, bodyPlain,
    //   urgency, imgSrc, progressValue, defaultIdentifier,
    //   actionButtons (JS array de {text, identifier}), timestamp (string "hh:mm")
    readonly property alias model: storedModel
    ListModel { id: storedModel }

    // Modelo de pills (OSD)
    // El OSD solo lo lee; el Store decide cuándo aparece y desaparece cada pill.
    ListModel { id: _osdModel }
    readonly property alias osdModel: _osdModel

    // Persistencia de timestamps
    //
    // NotificationServer { keepOnReload: true } preserva las notifs C++ vivas
    // entre reloads del config. Pero el ListModel y los timestamps viven en
    // este Singleton, que SÍ se recrea al recargar → se pierden.
    //
    // Solución: persistir a disco un mapa { nid → "hh:mm" }. En addToStore,
    // si la notif viene re-entregada por keepOnReload (nid ya en el mapa),
    // reutilizamos el timestamp original en lugar de generar uno nuevo, y
    // marcamos la entrada como "replay" para que NotificationOsd no la
    // muestre de nuevo en el toast.
    property var _persistedTs: ({})             // { String(nid) → { ts: "hh:mm", unread: bool } }
    on_PersistedTsChanged: recalculateUnreadCount()
    property var _persistedDismissed: []        // [ int ]
    property var _persistedHiddenProgress: []   // [ int ]
    property bool _wasReload: false
    property bool _tsFileLoadedOk: false
    property bool tsLoaded: false

    readonly property bool _isSecondaryEnv: (Quickshell.env("QS_LOCK_EDIT") === "1")
        || (Quickshell.env("QS_LOCK_TEST") === "1")
        || (Quickshell.env("QS_NO_NOTIF_SERVER") === "1")
    property bool _isSecondaryRuntime: false
    readonly property bool isSecondaryProcess: _isSecondaryEnv || _isSecondaryRuntime
    readonly property bool ownsServer: !isSecondaryProcess
    on_IsSecondaryRuntimeChanged: {
        if (_isSecondaryRuntime) {
            if (dndFileWatcher.running) dndFileWatcher.running = false
            if (dndReadProcess.running) dndReadProcess.running = false
            dndWatcherRestartTimer.stop()
        }
    }

    readonly property string dndFilePath: {
        var runtimeDir = Quickshell.env("XDG_RUNTIME_DIR");
        if (runtimeDir) return runtimeDir + "/quickshell-dnd";
        var user = Quickshell.env("USER") || "user";
        return "/dev/shm/quickshell-dnd-" + user;
    }

    // Guardar el estado en XDG_RUNTIME_DIR si está disponible (tmpfs seguro en RAM),
    // o fallback a un archivo con prefijo de usuario en /dev/shm para evitar colisiones y fugas.
    readonly property string _tsPath: {
        var runtimeDir = Quickshell.env("XDG_RUNTIME_DIR");
        if (runtimeDir) {
            return runtimeDir + "/quickshell-notifications-state.json";
        }
        var user = Quickshell.env("USER") || "user";
        return "/dev/shm/quickshell-notifications-state-" + user + ".json";
    }

    readonly property string _pidPath: {
        var runtimeDir = Quickshell.env("XDG_RUNTIME_DIR");
        if (runtimeDir) {
            return runtimeDir + "/quickshell-current-pid";
        }
        var user = Quickshell.env("USER") || "user";
        return "/dev/shm/quickshell-current-pid-" + user;
    }

    Process {
        id: pidCheckProc
        command: ["sh", "-c",
            "L=\"$1\"; S=\"$2\"; CPID=$PPID; " +
            "if [ \"${QS_LOCK_EDIT:-}\" = \"1\" ] || [ \"${QS_LOCK_TEST:-}\" = \"1\" ] || [ \"${QS_NO_NOTIF_SERVER:-}\" = \"1\" ]; then " +
            "  echo secondary; " +
            "elif [ -f \"$L\" ]; then " +
            "  OLD=$(cat \"$L\" 2>/dev/null || true); " +
            "  if [ \"$OLD\" = \"$CPID\" ]; then " +
            "    echo reload; " +
            "  elif [ -n \"$OLD\" ] && kill -0 \"$OLD\" 2>/dev/null && tr '\\0' ' ' < \"/proc/$OLD/cmdline\" 2>/dev/null | grep -q quickshell; then " +
            "    echo secondary; " +
            "  else " +
            "    echo \"$CPID\" > \"$L\"; " +
            "    rm -f \"$S\"; " +
            "    echo fresh; " +
            "  fi; " +
            "else " +
            "  echo \"$CPID\" > \"$L\"; " +
            "  rm -f \"$S\"; " +
            "  echo fresh; " +
            "fi",
            "--",
            root._pidPath,
            root._tsPath
        ]
        running: !root._isSecondaryEnv
        stdout: SplitParser {
            onRead: function(line) {
                var tag = line.trim()
                if (tag === "reload") root._wasReload = true
                else if (tag === "secondary") root._isSecondaryRuntime = true
            }
        }
        onExited: {
            if (root.isSecondaryProcess) {
                root.tsLoaded = true
                return
            }
            if (tsFile.path === root._tsPath) tsFile.reload()
            else tsFile.path = root._tsPath
        }
    }

    FileView {
        id: tsFile
        preload: true
        atomicWrites: true
        printErrors: false

        onLoaded: {
            try {
                var obj = JSON.parse(text() || "{}")
                if (obj && typeof obj === "object") {
                    if (obj.active && typeof obj.active === "object") {
                        root._persistedTs = obj.active
                        root._persistedDismissed = Array.isArray(obj.dismissed) ? obj.dismissed : []
                        root._persistedHiddenProgress = Array.isArray(obj.hiddenProgress) ? obj.hiddenProgress : []
                    } else {
                        // Migración desde el formato antiguo plano { nid: ts }
                        var migrated = {}
                        for (var k in obj) {
                            migrated[k] = { "ts": obj[k], "unread": false }
                        }
                        root._persistedTs = migrated
                        root._persistedDismissed = []
                        root._persistedHiddenProgress = []
                    }
                    root._tsFileLoadedOk = true
                } else {
                    root._persistedTs = ({})
                    root._persistedDismissed = []
                    root._persistedHiddenProgress = []
                    root._tsFileLoadedOk = false
                }
            } catch(e) {
                root._persistedTs = ({})
                root._persistedDismissed = []
                root._persistedHiddenProgress = []
                root._tsFileLoadedOk = false
            }
            root.tsLoaded = true
        }
        onLoadFailed: {
            root._persistedTs = ({})
            root._persistedDismissed = []
            root._persistedHiddenProgress = []
            root._tsFileLoadedOk = false
            root.tsLoaded = true
        }
    }

    function _saveTs() {
        if (!tsLoaded || root.isSecondaryProcess) return
        try {
            var data = {
                "active": root._persistedTs,
                "dismissed": root._persistedDismissed,
                "hiddenProgress": root._persistedHiddenProgress
            }
            tsFile.setText(JSON.stringify(data))
        } catch(e) {}
    }

    /**
     * Devuelve una instantánea serializable de todas las notificaciones activas (leídas y no leídas).
     */
    function getSnapshotList() {
        var out = []
        for (var i = 0; i < storedModel.count; i++) {
            var r = storedModel.get(i)
            if (!r) continue
            var k = String(r.notifId)
            var tsObj = root._persistedTs ? root._persistedTs[k] : null
            out.push({
                "notifId": r.notifId,
                "appName": String(r.appName || ""),
                "appIcon": String(r.appIcon || ""),
                "summary": String(r.summary || ""),
                "bodyRaw": String(r.bodyRaw || ""),
                "bodyPlain": String(r.bodyPlain || ""),
                "urgency": Number(r.urgency !== undefined ? r.urgency : 1),
                "imgSrc": String(r.imgSrc || ""),
                "timestamp": String(r.timestamp || ""),
                "unread": Boolean(tsObj && tsObj.unread)
            })
        }
        return out
    }

    function _syncPersistedHiddenProgress(save) {
        var keys = Object.keys(root._hiddenProgress)
        var arr = []
        for (var i = 0; i < keys.length; i++) {
            var n = parseInt(keys[i], 10)
            if (!isNaN(n)) arr.push(n)
        }
        root._persistedHiddenProgress = arr
        if (save !== false) root._saveTs()
    }

    function _addDismissed(nid, save) {
        if (save === undefined) save = true
        var numId = parseInt(nid, 10)
        var normId = isNaN(numId) ? nid : numId
        var arr = root._persistedDismissed.slice()
        if (arr.indexOf(normId) === -1) {
            arr.push(normId)
            if (arr.length > 500) arr.shift()
            root._persistedDismissed = arr
            if (save) root._saveTs()
        }
    }

    function isDismissed(nid) {
        var numId = parseInt(nid, 10)
        var normId = isNaN(numId) ? nid : numId
        return root._persistedDismissed.indexOf(normId) !== -1
    }

    // Badge de no leídas
    property int unreadCount: 0
    function markAllRead() {
        var keys = Object.keys(root._persistedTs)
        for (var i = 0; i < keys.length; i++) {
            var k = keys[i]
            if (root._persistedTs[k] && typeof root._persistedTs[k] === "object") {
                root._persistedTs[k].unread = false
            }
        }
        unreadCount = 0
        root._persistedTsChanged()
        root._saveTs()
    }

    function recalculateUnreadCount() {
        var count = 0
        var keys = Object.keys(root._persistedTs)
        for (var i = 0; i < keys.length; i++) {
            var k = keys[i]
            if (root._persistedTs[k] && root._persistedTs[k].unread) {
                count++
            }
        }
        unreadCount = count
    }

    // Objetos D-Bus vivos
    // Mantener la referencia aquí (no en el OSD) permite invocar acciones
    // desde el popup aunque el OSD ya haya expirado.
    property var liveObjects: ({})   // nid (int) → Notification C++ object
    property var liveConns:   ({})   // nid (int) → Connections (listener onClosed)
    property bool isBatchDismissing: false

    // Notificaciones de progreso activas ocultadas por el usuario (se difiere notif.dismiss()
    // para evitar flood de nuevos IDs con --replace-id; se restaura 1 sola vez si hay update).
    property var _hiddenProgress: ({})  // nid (int) → { notif, hiddenAt }
    property int _activeTrackedCount: 0
    property var _frozenOsdIds:   ({})  // nid (int) → true (pausada por expand/drag en OSD)
    property var _dirtyNotifs:    ({})  // String(nid) → { nid, timeoutChanged }

    function _updateActiveTrackedCount() {
        var next = Object.keys(root.liveObjects).length + Object.keys(root._hiddenProgress).length
        if (root._activeTrackedCount !== next) root._activeTrackedCount = next
    }

    onLiveObjectsChanged: root._updateActiveTrackedCount()

    // Señales
    // Emitida por removeFromOsd() para que el OSD limpie su estado visual
    // (expandedId, draggingNid) cuando el Store quita una pill.
    signal osdItemRemoved(int nid)
    // Emitida al actualizar una notif existente en-lugar (progreso, body, summary, etc.)
    signal notifUpdated(int nid)

    // Contador de notificaciones recibidas mientras DND está activo
    property int _dndMissedCount: 0

    // HANDLER: reaccionar a cambios en doNotDisturb
    //
    //   DND false→true:
    //     Reiniciar contador de notifs recibidas en silencio.
    //
    //   DND true→false:
    //     Si dndSummaryEnabled está activo y hubo notifs durante el silencio,
    //     disparar dndNotifyProcess con el resumen.
    onDoNotDisturbChanged: {
        if (root.isSecondaryProcess) return
        Quickshell.execDetached([
            "sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && printf '%s\\n' \"$2\" > \"$1\"",
            "sh", dndFilePath, (doNotDisturb ? "on" : "off")
        ])

        if (doNotDisturb) {
            _dndMissedCount = 0
        } else {
            var pending = _dndMissedCount
            _dndMissedCount = 0

            if (NotifOsdConfig.dndSummaryEnabled && pending > 0) {
                var msg = pending === 1
                    ? I18n.t("applets.notifications.dnd_disabled_body_singular")
                    : I18n.t("applets.notifications.dnd_disabled_body_plural").replace("%1", pending)

                Quickshell.execDetached([
                    "notify-send",
                    "--urgency=normal",
                    "--app-name=" + I18n.t("common.system"),
                    I18n.t("applets.notifications.dnd_disabled_title"),
                    msg
                ])
            }
        }
    }

    // PROCESO: watcher de ${XDG_STATE_HOME}/quickshell-dnd para control externo de DND
    property bool _destroyed: false
    property int _watcherFailures: 0

    Timer {
        id: resetFailuresTimer
        interval: 10000
        repeat: false
        onTriggered: root._watcherFailures = 0
    }

    Process {
        id: dndFileWatcher
        command: [
            "sh", "-c",
            "dir=\"$(dirname \"$1\")\"; base=\"$(basename \"$1\")\"; mkdir -p \"$dir\" && touch \"$1\" && exec inotifywait -m -q -e close_write,moved_to --include \"^${base}$\" --format '%e' \"$dir\"",
            "sh", dndFilePath
        ]
        running: !root.isSecondaryProcess
        stdout: SplitParser {
            onRead: function(line) {
                if (root._destroyed) return
                dndReadProcess.running = false
                dndReadProcess.running = true
            }
        }
        onRunningChanged: {
            if (running) {
                resetFailuresTimer.start()
            } else {
                resetFailuresTimer.stop()
            }
        }
        onExited: {
            if (root.isSecondaryProcess || root._destroyed) return
            root._watcherFailures++
            if (root._watcherFailures <= 3) {
                dndWatcherRestartTimer.start()
            } else {
                console.warn("[NotificationStore] dndFileWatcher failed too many times (likely inotifywait is not installed). Disabling DND file watcher.")
            }
        }
    }

    Process {
        id: dndReadProcess
        command: ["cat", dndFilePath]
        running: false
        onExited: running = false
        stdout: SplitParser {
            onRead: function(line) {
                if (root._destroyed) return
                var cmd = line.trim().toLowerCase()
                if (cmd === "on")
                    root.doNotDisturb = true
                else if (cmd === "off")
                    root.doNotDisturb = false
                else if (cmd === "toggle") {
                    root.doNotDisturb = !root.doNotDisturb
                    Quickshell.execDetached([
                        "sh", "-c",
                        "mkdir -p \"$(dirname \"$1\")\" && printf '%s\\n' \"$2\" > \"$1\"",
                        "sh", dndFilePath, (root.doNotDisturb ? "on" : "off")
                    ])
                }
            }
        }
    }

    // Timer de reinicio del watcher (5 segundos de pausa antes de reintentar)
    Timer {
        id: dndWatcherRestartTimer
        interval: 5000
        repeat:   false
        onTriggered: {
            if (!root.isSecondaryProcess && !root._destroyed) dndFileWatcher.running = true
        }
    }

    // addToStore — añadir notificación al store persistente
    //
    // Llamado desde NotificationOsd.onNotification, ANTES de decidir si mostrar
    // el OSD (para que DND no impida el almacenamiento).
    //
    // notif: objeto Notification D-Bus (ya con tracked=true)
    // data : { appIcon, imgSrc, progressValue, buttons, defaultIdentifier, bodyPlain }
    // Retorna "replay" si la notif venía de keepOnReload (no mostrar OSD),
    // "new" si es legítimamente nueva, "update" si es replace-id sobre una existente.
    function _evictOldestStored() {
        while (storedModel.count > 30) {
            var lastIdx = storedModel.count - 1
            var evictedNid = storedModel.get(lastIdx).notifId
            storedModel.remove(lastIdx)
            root._storeIdxCache = ({})
            if (!root._isInOsd(evictedNid)) {
                var evObj = root.liveObjects[evictedNid]
                var evConn = root.liveConns[evictedNid]
                if (evConn) evConn._dismissing = true
                if (evObj && evObj.tracked) {
                    try { evObj.dismiss() } catch(e) {}
                }
                root._addDismissed(evictedNid, false)
                root._removeInternal(evictedNid, false, false)
            }
        }
    }

    function addToStore(notif, data) {
        var nid    = notif.id
        var nidKey = String(nid)
        var fromLastGen = !!notif.lastGeneration

        if (_hiddenProgress[nid]) {
            delete _hiddenProgress[nid]
            _updateActiveTrackedCount()
            _syncPersistedHiddenProgress(false)
        }

        // 1. Si está en la lista de descartados, ignorarla y cerrarla D-Bus
        if (isDismissed(nid)) {
            if (notif && notif.tracked) {
                try { notif.dismiss() } catch(e) {}
            }
            return "dismissed"
        }

        // 2. Si viene de keepOnReload (lastGeneration) y estaba oculta por el usuario
        //    como barra de progreso activa, mantenerla oculta hasta el próximo update real.
        if (fromLastGen && _persistedHiddenProgress.indexOf(parseInt(nid, 10)) !== -1) {
            _hiddenProgress[nid] = { "notif": notif, "hiddenAt": Date.now() }
            _updateActiveTrackedCount()
            if (!liveConns[nid]) {
                var hConn = notifConnComp.createObject(root, { "targetNotif": notif, "nid": nid })
                liveConns[nid] = hConn; liveConnsChanged()
            }
            return "replay"
        }

        // 3. Si viene de keepOnReload tras un reload con JSON válido pero ya no existía en active,
        //    fue eliminada o desalojada (>30) antes del reload: cerrarla para no resucitarla.
        if (fromLastGen && _wasReload && _tsFileLoadedOk && (_persistedTs[nidKey] === undefined) && !notif.transient) {
            _addDismissed(nid, true)
            if (notif && notif.tracked) {
                try { notif.dismiss() } catch(e) {}
            }
            return "dismissed"
        }

        // Si ya existe en el modelo: actualizar campos en-lugar (replace-id).
        for (var j = 0; j < storedModel.count; j++) {
            if (storedModel.get(j).notifId === nid) {
                storedModel.setProperty(j, "summary",           notif.summary                              || "")
                storedModel.setProperty(j, "bodyRaw",           notif.body                                 || "")
                storedModel.setProperty(j, "bodyPlain",         data.bodyPlain                             || "")
                storedModel.setProperty(j, "urgency",           (notif.urgency != null) ? notif.urgency : 1)
                storedModel.setProperty(j, "progressValue",     (data.progressValue !== undefined) ? data.progressValue : -1)
                storedModel.setProperty(j, "imgSrc",            data.imgSrc                                || "")
                storedModel.setProperty(j, "appIcon",           data.appIcon                               || "")
                storedModel.setProperty(j, "defaultIdentifier", data.defaultIdentifier                     || "")
                storedModel.setProperty(j, "actionButtons",     JSON.stringify(data.buttons                || []))

                // Actualizar referencia D-Bus y reconectar el listener
                var oldConn = liveConns[nid]
                if (oldConn) { try { oldConn.destroy() } catch(e) {}; delete liveConns[nid] }

                liveObjects[nid] = notif; liveObjectsChanged()
                var conn = notifConnComp.createObject(root, { "targetNotif": notif, "nid": nid })
                liveConns[nid] = conn; liveConnsChanged()
                notifUpdated(nid)
                return "update"
            }
        }

        // Detectar replay (keepOnReload re-entregando una notif viva).
        // `notif.lastGeneration` es la fuente autoritativa de Quickshell C++; el mapa
        // persistido conserva el timestamp original y estado de lectura.
        var hasSavedTs = tsLoaded && (_persistedTs[nidKey] !== undefined)
        var isReplay   = fromLastGen || hasSavedTs
        var timestamp
        var isUnread = !fromLastGen

        if (hasSavedTs) {
            var saved = _persistedTs[nidKey]
            if (saved && typeof saved === "object") {
                timestamp = saved.ts
                isUnread = !!saved.unread
            } else {
                timestamp = saved
                isUnread = false
            }
        } else {
            timestamp = Qt.formatTime(new Date(), "hh:mm")
        }

        // Notif nueva (o replay): guardar referencia D-Bus
        _removeInternal(nid, false, false)

        liveObjects[nid] = notif; liveObjectsChanged()

        var conn2 = notifConnComp.createObject(root, { "targetNotif": notif, "nid": nid })
        liveConns[nid] = conn2; liveConnsChanged()

        // transient=true → no persistir en historial (spec §8: "transient" hint).
        // La notif igual aparece en el OSD; simplemente no va al popup de historial.
        var isTransient = !!notif.transient
        if (!isTransient) {
            storedModel.insert(0, {
                "notifId":           nid,
                "appName":           notif.appName                              || "",
                "appIcon":           data.appIcon                               || "",
                "summary":           notif.summary                              || "",
                "bodyRaw":           notif.body                                 || "",
                "bodyPlain":         data.bodyPlain                             || "",
                "urgency":           (notif.urgency != null) ? notif.urgency : 1,
                "imgSrc":            data.imgSrc                                || "",
                "progressValue":     (data.progressValue !== undefined) ? data.progressValue : -1,
                "defaultIdentifier": data.defaultIdentifier                     || "",
                "actionButtons":     JSON.stringify(data.buttons                || []),
                "timestamp":         timestamp
            })
            root._storeIdxCache = ({})

            // Limitar tamaño máximo del historial en memoria a 30 notificaciones (Bounded Buffer)
            _evictOldestStored()

            // Re-persistir timestamp y unread status
            _persistedTs[nidKey] = { "ts": timestamp, "unread": isUnread }
            _persistedTsChanged()
            _saveTs()
        }

        return isReplay ? "replay" : "new"
    }

    function _isInStoredModel(nid) {
        var nidStr = String(nid)
        for (var i = 0; i < storedModel.count; i++) {
            if (String(storedModel.get(i).notifId) === nidStr) return true
        }
        return false
    }

    function _isInOsd(nid) {
        var nidStr = String(nid)
        for (var i = 0; i < _osdModel.count; i++) {
            if (String(_osdModel.get(i).notifId) === nidStr) return true
        }
        return false
    }

    function _isActiveProgressNotif(notif) {
        if (!notif || !notif.tracked) return false
        var p = extractProgress(notif)
        return p >= 0 && p < 100
    }

    function _isInDeferredQueue(nid) {
        var nidStr = String(nid)
        for (var i = 0; i < _deferredOsdQueue.length; i++) {
            if (String(_deferredOsdQueue[i]) === nidStr) return true
        }
        return false
    }

    function _removeFromDeferredQueue(nid) {
        if (_deferredOsdQueue.length === 0) return
        var nidStr = String(nid)
        var next = _deferredOsdQueue.filter(function(id) { return String(id) !== nidStr })
        if (next.length !== _deferredOsdQueue.length) {
            _deferredOsdQueue = next
        }
    }

    function cleanupOrphanedNotifications() {
        var keys = Object.keys(liveObjects)
        for (var i = 0; i < keys.length; i++) {
            var nid = parseInt(keys[i])
            if (!_isInStoredModel(nid) && !_isInOsd(nid) && !_isInDeferredQueue(nid)) {
                _removeInternal(nid, false, true)
            }
        }

        // Expirar notificaciones de progreso ocultadas sin actualizaciones por > 180s
        var now = Date.now()
        var hiddenKeys = Object.keys(_hiddenProgress)
        for (var h = 0; h < hiddenKeys.length; h++) {
            var hNid = parseInt(hiddenKeys[h])
            var entry = _hiddenProgress[hNid]
            if (!entry || !entry.notif || !entry.notif.tracked || (now - entry.hiddenAt) > 180000) {
                if (entry && entry.notif && entry.notif.tracked) {
                    var hConn = liveConns[hNid]
                    if (hConn) hConn._dismissing = true
                    try { entry.notif.dismiss() } catch(e) {}
                }
                _addDismissed(hNid, true)
                _removeInternal(hNid, false, false)
            }
        }
    }

    Timer {
        interval: 60000
        running: root._activeTrackedCount > 0
        repeat: true
        onTriggered: root.cleanupOrphanedNotifications()
    }

    function _clearPersistedTsEntry(nid, saveTs) {
        var nidKey = String(nid)
        if (_persistedTs[nidKey] !== undefined) {
            delete _persistedTs[nidKey]
            _persistedTsChanged()
            if (saveTs) _saveTs()
        }
    }

    function _removeStoredEntry(nid) {
        var nidStr = String(nid)
        for (var i = 0; i < storedModel.count; i++) {
            if (String(storedModel.get(i).notifId) === nidStr) {
                storedModel.remove(i, 1)
                root._storeIdxCache = ({})
                break
            }
        }
    }

    function _hideActiveProgress(nid, notifObj, saveTs) {
        cancelOsdTimer(nid)
        _removeFromDeferredQueue(nid)
        delete _frozenOsdIds[nid]
        delete _dirtyNotifs[String(nid)]
        _hiddenProgress[nid] = { "notif": notifObj, "hiddenAt": Date.now() }
        _updateActiveTrackedCount()
        _syncPersistedHiddenProgress(false)

        if (liveObjects[nid] !== undefined) {
            delete liveObjects[nid]
            liveObjectsChanged()
        }

        _clearPersistedTsEntry(nid, saveTs)
        if (saveTs) _saveTs()
        _removeStoredEntry(nid)
        _removeFromOsdModelOnly(nid)
        osdItemRemoved(nid)
    }

    // _removeInternal — limpiar mapas y modelo SIN llamar D-Bus
    // emitSig=true → marca descartada, limpia OSD y emite osdItemRemoved
    function _removeInternal(nid, emitSig, saveTs) {
        if (saveTs === undefined) saveTs = true

        var conn = liveConns[nid]
        if (conn) {
            try { conn.destroy() } catch(e) {}
            delete liveConns[nid]
            liveConnsChanged()
        }

        if (liveObjects[nid] !== undefined) {
            delete liveObjects[nid]
            liveObjectsChanged()
        }

        if (_hiddenProgress[nid] !== undefined) {
            delete _hiddenProgress[nid]
            _updateActiveTrackedCount()
            _syncPersistedHiddenProgress(false)
        }
        delete _dirtyNotifs[String(nid)]
        delete _frozenOsdIds[nid]
        _removeFromDeferredQueue(nid)

        if (emitSig) {
            _addDismissed(nid, saveTs)
        }

        _clearPersistedTsEntry(nid, saveTs)
        _removeStoredEntry(nid)

        if (emitSig) {
            _removeFromOsdModelOnly(nid)
            osdItemRemoved(nid)
        }
    }

    function _dismissEntry(nid, saveTs) {
        if (nid === undefined || nid === null || nid === -1 || nid === "-1") return
        var targetId = parseInt(nid) || nid
        var notifObj = liveObjects[targetId] || liveObjects[nid]

        if (_isActiveProgressNotif(notifObj)) {
            _hideActiveProgress(targetId, notifObj, saveTs)
            return
        }

        _addDismissed(targetId, saveTs)

        var conn = liveConns[targetId] || liveConns[nid]
        if (conn) conn._dismissing = true

        if (notifObj && notifObj.tracked) {
            try { notifObj.dismiss() } catch(e) {}
        }

        _removeInternal(targetId, false, saveTs)
        _removeFromOsdModelOnly(targetId)
        osdItemRemoved(targetId)
    }

    // Descartar notif desde el popup (acción del usuario)
    function dismissNotif(nid) {
        _dismissEntry(nid, true)
    }

    // Descartar grupo de notificaciones en lote
    function dismissGroup(nids) {
        if (!nids || !Array.isArray(nids) || nids.length === 0) return
        root.isBatchDismissing = true
        try {
            for (var i = 0; i < nids.length; i++) {
                _dismissEntry(nids[i], false)
            }
            root._saveTs()
        } finally {
            root.isBatchDismissing = false
        }
    }

    // Limpiar todas las notificaciones
    function clearAll() {
        root.isBatchDismissing = true
        try {
            var keys = Object.keys(liveObjects)
            for (var i = 0; i < keys.length; i++) {
                var nid = parseInt(keys[i])
                _dismissEntry(nid, false)
            }
            root._saveTs()
        } finally {
            root.isBatchDismissing = false
        }
    }

    // Invocar una acción (desde el OSD o el popup)
    // Busca la acción por identifier, la invoca por D-Bus, y limpia el store.
    function invokeAction(nid, identifier) {
        var notif = liveObjects[nid]
        if (!notif) {
            _addDismissed(nid, true)
            _removeInternal(nid, false, true)
            return
        }

        // Marcar _dismissing ANTES de invoke()/dismiss() para que onClosed
        // no dispare _removeInternal reentrante.
        var conn = liveConns[nid]
        if (conn) conn._dismissing = true

        var invoked = false
        try {
            var acts = notif.actions
            if (acts) {
                for (var i = 0; i < acts.length; i++) {
                    if (String(acts[i].identifier) === String(identifier)) {
                        acts[i].invoke()
                        invoked = true
                        break
                    }
                }
            }
        } catch(e) { console.warn("NotificationStore.invokeAction:", e) }

        var keepResident = !!(notif && notif.resident && invoked)
        if (!keepResident) {
            _addDismissed(nid, true)
            if (notif && notif.tracked) {
                try { notif.dismiss() } catch(e) {}
            }
            _removeInternal(nid, false, true)
            _removeFromOsdModelOnly(nid)
            osdItemRemoved(nid)
        } else {
            if (conn) conn._dismissing = false
            removeFromOsd(nid, false)
        }
    }

    // Componente: listener de ciclo de vida y cambios en tiempo real de Notification D-Bus
    // Una instancia por notif activa; se destruye en _removeInternal.
    Component {
        id: notifConnComp
        Connections {
            property var targetNotif: null
            property int nid: -1
            property bool _dismissing: false

            function onClosed()               { if (!_dismissing) root._removeInternal(nid, true, true) }
            function onSummaryChanged()       { root._markNotifDirty(nid, false) }
            function onBodyChanged()          { root._markNotifDirty(nid, false) }
            function onHintsChanged()         { root._markNotifDirty(nid, false) }
            function onActionsChanged()       { root._markNotifDirty(nid, false) }
            function onUrgencyChanged()       { root._markNotifDirty(nid, false) }
            function onImageChanged()         { root._markNotifDirty(nid, false) }
            function onAppIconChanged()       { root._markNotifDirty(nid, false) }
            function onExpireTimeoutChanged() { root._markNotifDirty(nid, true) }

            target: targetNotif
        }
    }

    // HELPERS DE EXTRACCIÓN (consolidados — antes duplicados en OSD/Applet)
    function extractProgress(notif) {
        try {
            var h = notif.hints
            if (h) {
                var v = h["value"]
                if (v !== undefined && v !== null) {
                    var n = parseInt(v, 10)
                    if (!isNaN(n) && n >= 0 && n <= 100) return n
                }
            }
        } catch(e) {}
        return -1
    }

    function stripHtml(html) {
        if (!html) return ""
        return html
            .replace(/<br\s*\/?>/gi, " ")
            .replace(/<[^>]*>/g, "")
            .replace(/&amp;/g, "&")
            .replace(/&lt;/g, "<")
            .replace(/&gt;/g, ">")
            .replace(/&quot;/g, '"')
            .replace(/&#39;/g, "'")
            .replace(/\s+/g, " ")
            .trim()
    }

    function isPath(str) {
        if (!str) return false
        return str.startsWith("/") || str.startsWith("file://")
    }

    function extractImage(notif) {
        try {
            var img = notif.image
            if (img && img !== "") {
                var s = String(img)
                if (s !== "" && s !== "undefined") {
                    if (s.startsWith("/"))       return "file://" + s
                    if (s.startsWith("file://")) return s
                    return s
                }
            }
        } catch(e) {}
        try {
            var h = notif.hints
            if (h) {
                var p = h["image-path"] || h["image_path"] || ""
                if (p !== "") return p.startsWith("/") ? "file://" + p : p
            }
        } catch(e) {}
        return ""
    }

    function extractActionsData(notif) {
        var result = { "buttons": [], "defaultIdentifier": "" }
        try {
            var acts = notif.actions
            if (!acts) return result
            for (var i = 0; i < acts.length; i++) {
                var a = acts[i]
                if (!a) continue
                var id  = String(a.identifier || "")
                var txt = String(a.text != null ? a.text : "")
                if (id === "default")
                    result.defaultIdentifier = id
                else if (txt !== "")
                    result.buttons.push({ "text": txt, "identifier": id })
            }
        } catch(e) { console.warn("extractActionsData:", e) }
        return result
    }

    function resolveIcon(notif) {
        var icon = (notif.appIcon || "").trim()
        if (icon !== "") return icon
        try {
            var h = notif.hints
            if (h) {
                var de = h["desktop-entry"] || h["desktopEntry"] || ""
                if (de !== "") return de
            }
        } catch(e) {}
        return ""
    }

    function resolveIconUrl(iconStr) {
        if (!iconStr) return ""
        if (iconStr.startsWith("/") || iconStr.startsWith("file://")) {
            return AppService.resolveIcon(iconStr)
        }
        var app = AppService.appById(iconStr) || AppService.appByWindowClass(iconStr)
        if (app && app.icon) {
            var res = AppService.resolveIcon(app.icon)
            if (res !== "") return res
        }
        return AppService.resolveIcon(iconStr)
    }

    // Timers de auto-dismiss del osd
    property var _osdTimers:      ({})   // nid → Timer
    property var _osdUsedDefault: ({})   // nid → bool (usó defaultExpireMs)

    function cancelOsdTimer(nid) {
        var t = _osdTimers[nid]
        if (t) { try { t.stop(); t.destroy() } catch(e) {} }
        var m = Object.assign({}, _osdTimers);  delete m[nid];  _osdTimers = m
    }

    function scheduleOsdTimer(nid, ms, usedDefault) {
        cancelOsdTimer(nid)
        var t = _osdTimerComp.createObject(root, { "targetId": nid, "interval": ms })
        var m = Object.assign({}, _osdTimers);  m[nid] = t;  _osdTimers = m
        if (usedDefault !== undefined) {
            var d = Object.assign({}, _osdUsedDefault);  d[nid] = usedDefault;  _osdUsedDefault = d
        }
    }

    // Aliases públicos para el OSD (onExpandedIdChanged, DragHandler)
    function freezeOsdTimer(nid) {
        _frozenOsdIds[nid] = true
        cancelOsdTimer(nid)
    }
    function unfreezeOsdTimer(nid, ms) {
        delete _frozenOsdIds[nid]
        scheduleOsdTimer(nid, ms)
    }
    function unfreezeOsdTimerIfExpiring(nid, fallbackMs) {
        delete _frozenOsdIds[nid]
        var notif = liveObjects[nid]
        if (!notif || notif.urgency === 2 || notif.expireTimeout === 0) return
        var usedDef = osdTimerUsedDefault(nid)
        var ms = (fallbackMs !== undefined && fallbackMs !== null)
            ? fallbackMs
            : (usedDef ? Math.round(NotifOsdConfig.defaultExpireMs / 2) : 3000)
        scheduleOsdTimer(nid, ms, usedDef)
    }
    function osdTimerUsedDefault(nid)  { return !!_osdUsedDefault[nid] }

    Component {
        id: _osdTimerComp
        Timer {
            property int targetId: -1
            running: true
            repeat:  false
            onTriggered: { root.removeFromOsd(targetId, true); destroy() }
        }
    }

    function _scheduleOsdTimeoutIfNeeded(notif) {
        if (!notif) return
        if (notif.urgency === 2) {
            cancelOsdTimer(notif.id)
            return
        }
        var ms = notif.expireTimeout
        if (ms === 0) {
            cancelOsdTimer(notif.id)
            return
        }
        var usedDef = (ms < 0)
        if (usedDef) ms = NotifOsdConfig.defaultExpireMs
        scheduleOsdTimer(notif.id, ms, usedDef)
    }

    // Gestión del modelo osd

    // addToOsd: inserta/actualiza una pill en el OSD. Solo se llama si !DND.
    //
    // Orden de inserción depende de la posición del panel:
    // barAtBottom=false (default): insert(0) → nueva pill al TOP de la lista
    //                                              la lista crece hacia abajo desde el panel
    // barAtBottom=true: append() → nueva pill al BOTTOM de la lista
    //                                              la lista crece hacia arriba desde el panel
    // Esto garantiza que la pill nueva siempre aparezca adyacente al panel,
    // y que la animación de entrada salga desde detrás del panel en ambos casos.
    function addToOsd(notif, adData) {
        var bottom = BarStyleConfig.barAtBottom
        var pVal = extractProgress(notif)
        var imgSrc = extractImage(notif)
        var appIcon = resolveIcon(notif)
        var urgency = (notif.urgency != null) ? notif.urgency : 1
        var bodyPlain = stripHtml(notif.body || "")
        var actionsJson = JSON.stringify(adData.buttons || [])

        // Actualización en-lugar (replace-id): no destruye el delegate.
        for (var i = 0; i < _osdModel.count; i++) {
            if (_osdModel.get(i).notifId === notif.id) {
                _osdModel.setProperty(i, "summary",           notif.summary            || "")
                _osdModel.setProperty(i, "bodyRaw",           notif.body               || "")
                _osdModel.setProperty(i, "bodyPlain",         bodyPlain)
                _osdModel.setProperty(i, "urgency",           urgency)
                _osdModel.setProperty(i, "progressValue",     pVal)
                _osdModel.setProperty(i, "imgSrc",            imgSrc)
                _osdModel.setProperty(i, "appIcon",           appIcon)
                _osdModel.setProperty(i, "defaultIdentifier", adData.defaultIdentifier || "")
                _osdModel.setProperty(i, "actionButtons",     actionsJson)
                if (!_frozenOsdIds[notif.id]) {
                    _scheduleOsdTimeoutIfNeeded(notif)
                }
                return
            }
        }
        // Notif nueva: expulsar la más vieja si se supera el límite.
        if (_osdModel.count >= NotifOsdConfig.maxVisible) {
            // barAtBottom: la más vieja está en index 0 (top de lista = lejos del panel)
            // barAtTop: la más vieja está en el último índice (bottom de lista)
            var evictIdx = bottom ? 0 : (_osdModel.count - 1)
            var oldId = _osdModel.get(evictIdx).notifId
            _osdModel.remove(evictIdx, 1)
            root._osdIdxCache = ({})
            cancelOsdTimer(oldId)
            delete _frozenOsdIds[oldId]
            osdItemRemoved(oldId)
        }
        var entry = {
            "notifId":           notif.id,
            "appName":           notif.appName              || "",
            "appIcon":           appIcon,
            "summary":           notif.summary              || "",
            "bodyRaw":           notif.body                 || "",
            "bodyPlain":         bodyPlain,
            "urgency":           urgency,
            "imgSrc":            imgSrc,
            "progressValue":     pVal,
            "defaultIdentifier": adData.defaultIdentifier,
            "actionButtons":     actionsJson
        }
        if (bottom) {
            _osdModel.append(entry)   // nueva pill al final → cerca del panel abajo
        } else {
            _osdModel.insert(0, entry) // nueva pill al inicio → cerca del panel arriba
            root._osdIdxCache = ({})
        }
    }

    function _removeFromOsdModelOnly(nid) {
        cancelOsdTimer(nid)
        delete _frozenOsdIds[nid]
        var d = Object.assign({}, _osdUsedDefault);  delete d[nid];  _osdUsedDefault = d
        for (var i = 0; i < _osdModel.count; i++) {
            if (String(_osdModel.get(i).notifId) === String(nid)) {
                _osdModel.remove(i, 1)
                root._osdIdxCache = ({})
                return true
            }
        }
        return false
    }

    // removeFromOsd: quita la pill del OSD SIN llamar D-Bus dismiss salvo si es transient.
    // El objeto D-Bus sigue vivo en el store para acciones desde el popup.
    function removeFromOsd(nid, isExpired) {
        var removed = _removeFromOsdModelOnly(nid)
        if (removed) osdItemRemoved(nid)

        if (!root._isInStoredModel(nid)) {
            var notif = liveObjects[nid]
            if (isExpired) {
                if (notif && notif.tracked) {
                    var conn = liveConns[nid]
                    if (conn) conn._dismissing = true
                    try { notif.expire() } catch(e) {}
                }
                root._removeInternal(nid, false, true)
            } else if (notif) {
                root._dismissEntry(nid, true)
            } else {
                root._removeInternal(nid, false, true)
            }
        }
    }

    // AUTO-DND: Detección reactiva en tiempo real vía Hyprland.focusedWorkspace.hasFullscreen
    readonly property bool activeWorkspaceHasFullscreen: (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen) ? true : false

    onActiveWorkspaceHasFullscreenChanged: {
        if (NotifOsdConfig.autoDndEnabled) {
            root.doNotDisturb = activeWorkspaceHasFullscreen
        }
    }

    Connections {
        target: NotifOsdConfig
        function onAutoDndEnabledChanged() {
            if (NotifOsdConfig.autoDndEnabled) {
                root.doNotDisturb = root.activeWorkspaceHasFullscreen
            } else {
                root.doNotDisturb = false
            }
        }
    }

    // DND POR GRABACIÓN: Ocultar OSD y suprimir toasts mientras se graba pantalla
    readonly property bool isRecordingMuted: NotifOsdConfig.dndWhileRecording && RecordingState.recording

    function clearOsd(keepActiveProgress) {
        for (var i = _osdModel.count - 1; i >= 0; i--) {
            var item = _osdModel.get(i)
            if (keepActiveProgress && item.progressValue !== undefined && item.progressValue >= 0 && item.progressValue < 100) {
                continue
            }
            removeFromOsd(item.notifId, false)
        }
    }

    onIsRecordingMutedChanged: {
        if (isRecordingMuted) {
            // Expulsar pills actualmente visibles en el OSD para que no salgan en la grabación
            clearOsd(false)
        }
    }

    Component.onCompleted: {
        if (root._isSecondaryEnv) {
            root.tsLoaded = true
        }
        if (!root.isSecondaryProcess) {
            dndReadProcess.running = true
        }
        if (NotifOsdConfig.autoDndEnabled) {
            root.doNotDisturb = root.activeWorkspaceHasFullscreen
        }
    }

    // Caches de índice nid→posición para actualizaciones O(1)
    property var _storeIdxCache: ({})
    property var _osdIdxCache:   ({})

    function _findModelIndex(listModel, cache, nid) {
        var nidKey = String(nid)
        var idx = cache[nidKey]
        if (idx === undefined || idx >= listModel.count || listModel.get(idx).notifId !== nid) {
            idx = -1
            for (var i = 0; i < listModel.count; i++) {
                if (listModel.get(i).notifId === nid) { idx = i; break }
            }
            if (idx >= 0) cache[nidKey] = idx
            else          delete cache[nidKey]
        }
        return idx
    }

    function findStoredIndex(nid) {
        return _findModelIndex(storedModel, _storeIdxCache, nid)
    }

    function _markNotifDirty(nid, timeoutChanged) {
        if (nid === undefined || nid === null || nid < 0) return
        var k = String(nid)
        var existing = _dirtyNotifs[k]
        _dirtyNotifs[k] = {
            "nid": nid,
            "timeoutChanged": (existing ? existing.timeoutChanged : false) || !!timeoutChanged
        }
        if (!_updateFlushTimer.running) {
            _updateFlushTimer.start()
        }
    }

    Timer {
        id: _updateFlushTimer
        interval: 16
        repeat: false
        onTriggered: root._flushNotifUpdates()
    }

    function _restoreHiddenProgress(notif) {
        var nid = notif.id
        var nidKey = String(nid)
        var adData = extractActionsData(notif)
        var bodyPlain = stripHtml(notif.body || "")
        var pVal = extractProgress(notif)
        var imgSrc = extractImage(notif)
        var appIcon = resolveIcon(notif)
        var urgency = (notif.urgency != null) ? notif.urgency : 1

        if (!!notif.transient && (doNotDisturb || isRecordingMuted)) {
            _removeInternal(nid, false, false)
            return
        }

        liveObjects[nid] = notif
        liveObjectsChanged()

        if (!notif.transient) {
            var ts = Qt.formatTime(new Date(), "hh:mm")
            storedModel.insert(0, {
                "notifId":           nid,
                "appName":           notif.appName      || "",
                "appIcon":           appIcon,
                "summary":           notif.summary      || "",
                "bodyRaw":           notif.body         || "",
                "bodyPlain":         bodyPlain,
                "urgency":           urgency,
                "imgSrc":            imgSrc,
                "progressValue":     pVal,
                "defaultIdentifier": adData.defaultIdentifier || "",
                "actionButtons":     JSON.stringify(adData.buttons || []),
                "timestamp":         ts
            })
            root._storeIdxCache = ({})

            _evictOldestStored()

            _persistedTs[nidKey] = { "ts": ts, "unread": true }
            _persistedTsChanged()
            _saveTs()
        }

        _showOrDeferOsd(notif, adData)
    }

    function _syncLiveNotifModels(notif, timeoutChanged) {
        var nid = notif.id
        var adData = extractActionsData(notif)
        var bodyPlain = stripHtml(notif.body || "")
        var pVal = extractProgress(notif)
        var imgSrc = extractImage(notif)
        var appIcon = resolveIcon(notif)
        var urgency = (notif.urgency != null) ? notif.urgency : 1
        var actionsJson = JSON.stringify(adData.buttons || [])

        var sIdx = _findModelIndex(storedModel, _storeIdxCache, nid)
        if (sIdx >= 0) {
            storedModel.setProperty(sIdx, "summary",           notif.summary            || "")
            storedModel.setProperty(sIdx, "bodyRaw",           notif.body               || "")
            storedModel.setProperty(sIdx, "bodyPlain",         bodyPlain)
            storedModel.setProperty(sIdx, "urgency",           urgency)
            storedModel.setProperty(sIdx, "progressValue",     pVal)
            storedModel.setProperty(sIdx, "imgSrc",            imgSrc)
            storedModel.setProperty(sIdx, "appIcon",           appIcon)
            storedModel.setProperty(sIdx, "defaultIdentifier", adData.defaultIdentifier || "")
            storedModel.setProperty(sIdx, "actionButtons",     actionsJson)
            notifUpdated(nid)
        }

        var oIdx = _findModelIndex(_osdModel, _osdIdxCache, nid)
        if (oIdx >= 0) {
            _osdModel.setProperty(oIdx, "summary",           notif.summary            || "")
            _osdModel.setProperty(oIdx, "bodyRaw",           notif.body               || "")
            _osdModel.setProperty(oIdx, "bodyPlain",         bodyPlain)
            _osdModel.setProperty(oIdx, "urgency",           urgency)
            _osdModel.setProperty(oIdx, "progressValue",     pVal)
            _osdModel.setProperty(oIdx, "imgSrc",            imgSrc)
            _osdModel.setProperty(oIdx, "appIcon",           appIcon)
            _osdModel.setProperty(oIdx, "defaultIdentifier", adData.defaultIdentifier || "")
            _osdModel.setProperty(oIdx, "actionButtons",     actionsJson)

            if (!_frozenOsdIds[nid] && (timeoutChanged || _osdTimers[nid] !== undefined)) {
                _scheduleOsdTimeoutIfNeeded(notif)
            }
        }
    }

    function _flushNotifUpdates() {
        var pending = _dirtyNotifs
        _dirtyNotifs = ({})
        var keys = Object.keys(pending)
        for (var i = 0; i < keys.length; i++) {
            var info = pending[keys[i]]
            var nid = info.nid
            var timeoutChanged = info.timeoutChanged

            var hiddenEntry = _hiddenProgress[nid]
            if (hiddenEntry && hiddenEntry.notif) {
                var hNotif = hiddenEntry.notif
                delete _hiddenProgress[nid]
                _updateActiveTrackedCount()
                _syncPersistedHiddenProgress(false)
                if (!hNotif.tracked) continue
                _restoreHiddenProgress(hNotif)
                continue
            }

            var notif = liveObjects[nid]
            if (!notif) continue
            _syncLiveNotifModels(notif, timeoutChanged)
        }
    }

    // Ingesta de notificaciones d-bus
    //
    // Buffer de arranque: NotificationServer.keepOnReload re-entrega las notifs
    // vivas antes de que el JSON de timestamps haya cargado del disco. Sin buffer,
    // todas pasarían como "new" y se re-mostrarían en el OSD con timestamp actual.
    property var _pendingNotifs: []
    property var _deferredOsdQueue: []

    Timer {
        id: _flushDeferredOsdTimer
        interval: 220
        repeat: false
        onTriggered: root._flushDeferredOsd()
    }

    Connections {
        target: OverlayManager
        function onSuppressesNotificationsChanged() {
            if (root.isSecondaryProcess || root._destroyed) return
            if (OverlayManager.suppressesNotifications) {
                _flushDeferredOsdTimer.stop()
            } else if (root._deferredOsdQueue.length > 0) {
                _flushDeferredOsdTimer.restart()
            }
        }
    }

    function _enqueueDeferredOsd(nid) {
        var nidStr = String(nid)
        var q = _deferredOsdQueue.slice()
        for (var i = 0; i < q.length; i++) {
            if (String(q[i]) === nidStr) return
        }
        q.push(nid)
        while (q.length > 30) {
            var dropped = q.shift()
            var dObj = liveObjects[dropped]
            if (dObj && !!dObj.transient) {
                _removeInternal(dropped, false, false)
            }
        }
        _deferredOsdQueue = q
    }

    function _showOrDeferOsd(notif, adData) {
        if (!notif) return
        if (doNotDisturb || isRecordingMuted) {
            if (!!notif.transient) {
                _removeInternal(notif.id, false, false)
            }
            return
        }
        if (OverlayManager.suppressesNotifications) {
            _enqueueDeferredOsd(notif.id)
            return
        }
        addToOsd(notif, adData)
        _scheduleOsdTimeoutIfNeeded(notif)
    }

    function _flushDeferredOsd() {
        if (root._destroyed || root.isSecondaryProcess) return
        if (OverlayManager.suppressesNotifications) return
        if (_deferredOsdQueue.length === 0) return

        var queue = _deferredOsdQueue
        _deferredOsdQueue = []

        if (doNotDisturb || isRecordingMuted) {
            for (var d = 0; d < queue.length; d++) {
                var dNid = queue[d]
                var dNotif = liveObjects[dNid]
                if (dNotif && !!dNotif.transient) {
                    _removeInternal(dNid, false, false)
                }
            }
            return
        }

        var valid = []
        for (var i = 0; i < queue.length; i++) {
            var nid = queue[i]
            var notif = liveObjects[nid]
            if (!notif || !notif.tracked || isDismissed(nid)) continue
            if (!notif.transient) {
                var tsObj = _persistedTs[String(nid)]
                if (tsObj && typeof tsObj === "object" && !tsObj.unread) continue
            }
            valid.push(nid)
        }

        var maxVis = Math.max(1, NotifOsdConfig.maxVisible || 1)
        var startIdx = Math.max(0, valid.length - maxVis)

        // Limpiar transient que no se alcanzarán a mostrar por límite maxVisible
        for (var s = 0; s < startIdx; s++) {
            var skippedId = valid[s]
            var skippedNotif = liveObjects[skippedId]
            if (skippedNotif && !!skippedNotif.transient) {
                _removeInternal(skippedId, false, false)
            }
        }

        // Mostrar en orden cronológico (las más recientes quedan junto a la barra)
        // Sin llamar addToStore(): preserva intacta la hora original de envío.
        for (var j = startIdx; j < valid.length; j++) {
            var showId = valid[j]
            var showNotif = liveObjects[showId]
            if (!showNotif || !showNotif.tracked) continue
            var adData = extractActionsData(showNotif)
            addToOsd(showNotif, adData)
            _scheduleOsdTimeoutIfNeeded(showNotif)
        }
    }

    function _processNotif(notif) {
        var adData    = extractActionsData(notif)
        var bodyPlain = stripHtml(notif.body || "")

        var kind = addToStore(notif, {
            "appIcon":           resolveIcon(notif),
            "imgSrc":            extractImage(notif),
            "progressValue":     extractProgress(notif),
            "buttons":           adData.buttons,
            "defaultIdentifier": adData.defaultIdentifier,
            "bodyPlain":         bodyPlain
        })

        if (kind === "replay" || kind === "dismissed") return
        if (doNotDisturb || isRecordingMuted) {
            if (doNotDisturb && kind === "new" && !notif.transient) {
                _dndMissedCount++
            }
            if (!!notif.transient) {
                _removeInternal(notif.id, false, false)
            }
            return
        }

        _showOrDeferOsd(notif, adData)
    }

    // Flush del buffer cuando los timestamps terminan de cargar
    onTsLoadedChanged: {
        if (!tsLoaded) return
        var arr = _pendingNotifs
        _pendingNotifs = []
        for (var i = 0; i < arr.length; i++) _processNotif(arr[i])
    }

    // Receptor D-Bus
    // NOTA: NotificationServer requiere Scope o subclase. Singleton extiende
    // Scope en Quickshell, por lo que debería funcionar. Si no, usar plan B:
    // mantener el bloque en NotificationOsd y llamar _processNotif() desde allí.
    NotificationServer {
        keepOnReload:         true
        persistenceSupported: true
        actionsSupported:     true
        bodySupported:        true
        bodyMarkupSupported:  true
        bodyImagesSupported:  true
        imageSupported:       true

        onNotification: function(notif) {
            if (root.isSecondaryProcess) return
            notif.tracked = true
            if (!root.tsLoaded) {
                root._pendingNotifs.push(notif)
                return
            }
            root._processNotif(notif)
        }
    }

    // Limpieza al destruir el singleton (evita orfanatos en soft-reload)
    Component.onDestruction: {
        _destroyed = true
        try { tsFile.waitForJob() } catch(e) {}
        if (dndFileWatcher.running)         dndFileWatcher.running         = false
        if (pidCheckProc.running)           pidCheckProc.running           = false
        if (dndReadProcess.running)         dndReadProcess.running         = false
        if (resetFailuresTimer.running)     resetFailuresTimer.stop()
        if (dndWatcherRestartTimer.running) dndWatcherRestartTimer.stop()
        if (_updateFlushTimer.running)      _updateFlushTimer.stop()
        if (_flushDeferredOsdTimer.running) _flushDeferredOsdTimer.stop()
    }
}
