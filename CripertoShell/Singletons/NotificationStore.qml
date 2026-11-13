pragma Singleton
// ─────────────────────────────────────────────────────────────────────────────
// NotificationStore.qml  —  Estado persistente de notificaciones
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
//   addToStore()  → tracked=true ya en NotificationOsd
//   Vive aquí hasta que:
//     a) dismissNotif()    → usuario descarta desde el popup → notif.dismiss()
//     b) invokeAction()    → usuario activa una acción → acts[i].invoke()
//     c) clearAll()        → usuario limpia todo → notif.dismiss() en todas
//     d) onClosed externo  → la app cierra su propia notif → _removeInternal()
//
// CONTROL EXTERNO DE DND:
//   Escribir cualquiera de estos valores en ${HOME}/.local/state/quickshell-dnd:
//     echo on     > ${HOME}/.local/state/quickshell-dnd   → activar DND
//     echo off    > ${HOME}/.local/state/quickshell-dnd   → desactivar DND
//     echo toggle > ${HOME}/.local/state/quickshell-dnd   → alternar DND
//
//   El archivo es creado automáticamente al arrancar si no existe.
//   Un proceso inotifywait lo observa en tiempo real; cada vez que se escribe
//   en él se lee el contenido y se actualiza doNotDisturb en consecuencia.
//
//   Ejemplo de keybind en Hyprland:
//     bind = $mod, F10, exec, echo toggle > ${HOME}/.local/state/quickshell-dnd
// ─────────────────────────────────────────────────────────────────────────────
import CripertoShell 1.0
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io   // Process + SplitParser (watcher DND y notify-send)
import Quickshell.Services.Notifications

Singleton {
    id: root

    // ── Do Not Disturb ────────────────────────────────────────────────────────
    // Cuando es true el OSD no muestra pills; las notifs se guardan igual aquí.
    property bool doNotDisturb: false

    // ── Lista persistente ─────────────────────────────────────────────────────
    // Campos de cada entrada:
    //   notifId, appName, appIcon, summary, bodyRaw, bodyPlain,
    //   urgency, imgSrc, progressValue, defaultIdentifier,
    //   actionButtons (JS array de {text, identifier}), timestamp (string "hh:mm")
    readonly property alias model: storedModel
    ListModel { id: storedModel }

    // ── Modelo de pills (OSD) ─────────────────────────────────────────────────
    // El OSD solo lo lee; el Store decide cuándo aparece y desaparece cada pill.
    ListModel { id: _osdModel }
    readonly property alias osdModel: _osdModel

    // ─────────────────────────────────────────────────────────────────────────
    // PERSISTENCIA DE TIMESTAMPS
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
    // ─────────────────────────────────────────────────────────────────────────
    property var _persistedTs: ({})        // { String(nid) → { ts: "hh:mm", unread: bool } }
    on_PersistedTsChanged: recalculateUnreadCount()
    property var _persistedDismissed: []   // [ int ]
    property bool tsLoaded: false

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
            "if [ -f \"$L\" ] && [ \"$(cat \"$L\" 2>/dev/null)\" = \"$CPID\" ]; then " +
            "  echo reload; " +
            "else " +
            "  echo \"$CPID\" > \"$L\"; " +
            "  rm -f \"$S\"; " +
            "  echo fresh; " +
            "fi",
            "--",
            root._pidPath,
            root._tsPath
        ]
        running: true
        onExited: tsFile.path = root._tsPath
    }

    FileView {
        id: tsFile
        printErrors: false

        onLoaded: {
            try {
                var obj = JSON.parse(text() || "{}")
                if (obj && typeof obj === "object") {
                    if (obj.active && typeof obj.active === "object") {
                        root._persistedTs = obj.active
                        if (Array.isArray(obj.dismissed)) {
                            root._persistedDismissed = obj.dismissed
                        } else {
                            root._persistedDismissed = []
                        }
                    } else {
                        // Migración desde el formato antiguo plano { nid: ts }
                        var migrated = {}
                        for (var k in obj) {
                            migrated[k] = { "ts": obj[k], "unread": false }
                        }
                        root._persistedTs = migrated
                        root._persistedDismissed = []
                    }
                } else {
                    root._persistedTs = ({})
                    root._persistedDismissed = []
                }
            } catch(e) {
                root._persistedTs = ({})
                root._persistedDismissed = []
            }
            root.tsLoaded = true
        }
        onLoadFailed: {
            root._persistedTs = ({})
            root._persistedDismissed = []
            root.tsLoaded = true
        }
    }

    function _saveTs() {
        if (!tsLoaded) return
        try {
            var data = {
                "active": root._persistedTs,
                "dismissed": root._persistedDismissed
            }
            tsFile.setText(JSON.stringify(data))
        } catch(e) {}
    }

    function _addDismissed(nid, save) {
        if (save === undefined) save = true
        var arr = root._persistedDismissed.slice()
        if (arr.indexOf(nid) === -1) {
            arr.push(nid)
            if (arr.length > 500) arr.shift()
            root._persistedDismissed = arr
            if (save) root._saveTs()
        }
    }

    function isDismissed(nid) {
        return root._persistedDismissed.indexOf(nid) !== -1
    }

    // ── Badge de no leídas ────────────────────────────────────────────────────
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

    // ── Objetos D-Bus vivos ───────────────────────────────────────────────────
    // Mantener la referencia aquí (no en el OSD) permite invocar acciones
    // desde el popup aunque el OSD ya haya expirado.
    property var liveObjects: ({})   // nid (int) → Notification C++ object
    property var liveConns:   ({})   // nid (int) → Connections (listener onClosed)
    property bool isBatchDismissing: false

    // Cache de notificaciones descartadas para evitar flood con replace-id
    property var _dismissedTracked: ({})
    property var _dismissedTrackedKeys: []

    function _keepDismissedTracked(nid, notif) {
        if (_dismissedTracked[nid] !== undefined) return
        _dismissedTracked[nid] = notif
        _dismissedTrackedKeys.push(nid)

        if (_dismissedTrackedKeys.length > 50) {
            var oldNid = _dismissedTrackedKeys.shift()
            var oldNotif = _dismissedTracked[oldNid]
            if (oldNotif) {
                if (oldNotif.tracked) {
                    try { oldNotif.tracked = false } catch(e) {}
                }
                delete _dismissedTracked[oldNid]
            }
        }
    }

    // ── Señales ───────────────────────────────────────────────────────────────
    // Emitida por removeFromOsd() para que el OSD limpie su estado visual
    // (expandedId, draggingNid) cuando el Store quita una pill.
    signal osdItemRemoved(int nid)

    // ─────────────────────────────────────────────────────────────────────────
    // PROP INTERNA: snapshot de model.count al activar DND
    //
    // Cuando doNotDisturb pasa a true, se guarda aquí la cantidad de notifs
    // existentes en ese momento. Al desactivar DND, la diferencia entre
    // storedModel.count y este valor es exactamente cuántas llegaron durante
    // el silencio, y se usa para construir el mensaje del notify-send.
    // ─────────────────────────────────────────────────────────────────────────
    property int _dndBaseCount: 0

    // ─────────────────────────────────────────────────────────────────────────
    // HANDLER: reaccionar a cambios en doNotDisturb
    //
    //   DND false→true:
    //     Tomar un snapshot de storedModel.count como referencia de partida.
    //
    //   DND true→false:
    //     Calcular cuántas notifs llegaron = storedModel.count − _dndBaseCount.
    //     Si hay alguna, armar el mensaje y disparar dndNotifyProcess.
    //     Resetear _dndBaseCount = 0 para el próximo ciclo.
    // ─────────────────────────────────────────────────────────────────────────
    onDoNotDisturbChanged: {
        dndWriteProcess.command = [
            "sh", "-c",
            "echo " + (doNotDisturb ? "on" : "off") + " > " + dndFilePath
        ]
        dndWriteProcess.running = true

        if (doNotDisturb) {
            // DND se activó: guardar cantidad actual de notifs como referencia
            _dndBaseCount = storedModel.count

        } else {
            // DND se desactivó: calcular cuántas llegaron durante el silencio
            var pending = storedModel.count - _dndBaseCount

            if (pending > 0) {
                // Mensaje en singular o plural según la cantidad
                var msg = pending === 1
                    ? I18n.t("applets.notifications.dnd_disabled_body_singular")
                    : I18n.t("applets.notifications.dnd_disabled_body_plural").replace("%1", pending)

                // Inyectar el comando y disparar el proceso
                dndNotifyProcess.command = [
                    "notify-send",
                    "--urgency=normal",
                    "--app-name=" + I18n.t("common.system"),
                    I18n.t("applets.notifications.dnd_disabled_title"),
                    msg
                ]
                dndNotifyProcess.running = true
            }

            // Resetear la base para el próximo ciclo
            _dndBaseCount = 0
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // PROCESO: notify-send al desactivar DND
    //
    // El array `command` se inyecta dinámicamente en onDoNotDisturbChanged
    // antes de poner running=true. onExited resetea running=false para
    // permitir reutilización en el próximo ciclo de DND.
    //
    // Nota: la notif que esto genera llega al store con DND ya desactivado,
    // y _dndBaseCount ya reseteado a 0, por lo que no produce ningún loop.
    // ─────────────────────────────────────────────────────────────────────────
    Process {
        id: dndNotifyProcess
        onExited: running = false   // Limpiar para reutilización
    }

    // ─────────────────────────────────────────────────────────────────────────
    // PROCESO: watcher de ${HOME}/.local/state/quickshell-dnd para control externo de DND
    //
    // Por qué inotifywait y no FileView:
    //   FileView usa QFileSystemWatcher de Qt, que en algunos entornos no
    //   detecta cambios hechos con redirección de shell ("echo > archivo")
    //   porque esa operación trunca y recrea el archivo en vez de modificarlo.
    //   inotifywait escucha el evento close_write del kernel directamente,
    //   que sí se dispara con cualquier escritura, incluyendo redirecciones.
    //
    // Flujo del script:
    //   1. `touch` crea el archivo si no existe (para que inotifywait no falle)
    //   2. El `while` llama inotifywait en loop; -qq suprime toda su salida
    //      propia (solo pasa el stdout del `cat` al proceso QML)
    //   3. Cuando el archivo cambia, `cat` imprime el contenido nuevo
    //   4. SplitParser recibe cada línea y actualiza doNotDisturb
    //
    // El proceso vive toda la sesión (running: true). Si muere (ej: inotifywait
    // no instalado), dndWatcherRestartTimer lo reinicia tras 5 segundos para
    // no generar un loop de CPU.
    // ─────────────────────────────────────────────────────────────────────────
    property int _watcherFailures: 0

    Timer {
        id: resetFailuresTimer
        interval: 10000
        repeat: false
        onTriggered: root._watcherFailures = 0
    }

    Process {
        id: dndFileWatcher
        command: ["sh", "-c", "touch " + dndFilePath + " && exec inotifywait -m -q -e close_write --format '%e' " + dndFilePath]
        running: true
        stdout: SplitParser {
            onRead: function(line) {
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
                var cmd = line.trim().toLowerCase()
                if (cmd === "on")
                    root.doNotDisturb = true
                else if (cmd === "off")
                    root.doNotDisturb = false
                else if (cmd === "toggle") {
                    root.doNotDisturb = !root.doNotDisturb
                    dndWriteProcess.command = [
                        "sh", "-c",
                        "echo " + (root.doNotDisturb ? "on" : "off") + " > " + dndFilePath
                    ]
                    dndWriteProcess.running = true
                }
            }
        }
    }

    // Timer de reinicio del watcher (5 segundos de pausa antes de reintentar)
    Timer {
        id: dndWatcherRestartTimer
        interval: 5000
        repeat:   false
        onTriggered: dndFileWatcher.running = true
    }

    // Proceso para sobreescribir el archivo DND con "on"/"off" tras un toggle
    Process {
        id: dndWriteProcess
        onExited: running = false
    }

    // ─────────────────────────────────────────────────────────────────────────
    // addToStore — añadir notificación al store persistente
    //
    // Llamado desde NotificationOsd.onNotification, ANTES de decidir si mostrar
    // el OSD (para que DND no impida el almacenamiento).
    //
    // notif: objeto Notification D-Bus (ya con tracked=true)
    // data : { appIcon, imgSrc, progressValue, buttons, defaultIdentifier, bodyPlain }
    // ─────────────────────────────────────────────────────────────────────────
    // Retorna "replay" si la notif venía de keepOnReload (no mostrar OSD),
    // "new" si es legítimamente nueva, "update" si es replace-id sobre una existente.
    function addToStore(notif, data) {
        var nid    = notif.id
        var nidKey = String(nid)

        // 1. Si está en la lista de descartados, ignorarla y cerrarla D-Bus
        if (isDismissed(nid)) {
            if (notif && notif.tracked) {
                try { notif.dismiss() } catch(e) {}
            }
            return "dismissed"
        }

        // Si ya existe en el modelo: actualizar campos en-lugar (replace-id).
        for (var j = 0; j < storedModel.count; j++) {
            if (storedModel.get(j).notifId === nid) {
                storedModel.setProperty(j, "summary",       notif.summary        || "")
                storedModel.setProperty(j, "bodyRaw",       notif.body           || "")
                storedModel.setProperty(j, "bodyPlain",     data.bodyPlain       || "")
                storedModel.setProperty(j, "progressValue", (data.progressValue !== undefined) ? data.progressValue : -1)
                storedModel.setProperty(j, "imgSrc",        data.imgSrc          || "")
                storedModel.setProperty(j, "appIcon",       data.appIcon         || "")
                storedModel.setProperty(j, "actionButtons", JSON.stringify(data.buttons || []))

                // Actualizar referencia D-Bus y reconectar el listener de cierre
                var oldConn = liveConns[nid]
                if (oldConn) { try { oldConn.destroy() } catch(e) {}; delete liveConns[nid] }

                liveObjects[nid] = notif; liveObjectsChanged()
                var conn = closeConnComp.createObject(root, { "targetNotif": notif, "nid": nid })
                liveConns[nid] = conn; liveConnsChanged()
                return "update"
            }
        }

        // Detectar replay (keepOnReload re-entregando una notif viva).
        // Si el nid está en el mapa persistido pero NO en el storedModel (que
        // se recrea junto al singleton), es una re-entrega del server.
        var isReplay  = tsLoaded && (_persistedTs[nidKey] !== undefined)
        var timestamp
        var isUnread = true

        if (isReplay) {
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
        _removeInternal(nid, false)

        liveObjects[nid] = notif; liveObjectsChanged()

        var conn2 = closeConnComp.createObject(root, { "targetNotif": notif, "nid": nid })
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

            // Limitar tamaño máximo del historial en memoria a 30 notificaciones (Bounded Buffer)
            while (storedModel.count >= 30) {
                var lastIdx = storedModel.count - 1
                var evictedNid = storedModel.get(lastIdx).notifId
                storedModel.remove(lastIdx)
                if (!root._isInOsd(evictedNid)) {
                    root._removeInternal(evictedNid, false)
                }
            }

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

    function cleanupOrphanedNotifications() {
        var keys = Object.keys(liveObjects)
        for (var i = 0; i < keys.length; i++) {
            var k = keys[i]
            var nid = parseInt(k)
            if (!_isInStoredModel(nid) && !_isInOsd(nid)) {
                _removeInternal(nid, false)
            }
        }
    }

    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: root.cleanupOrphanedNotifications()
    }

    // ─────────────────────────────────────────────────────────────────────────
    // _removeInternal — limpiar mapas y modelo SIN llamar D-Bus
    // emitSig=true → llama removeFromOsd() y emite osdItemRemoved
    // ─────────────────────────────────────────────────────────────────────────
    function _removeInternal(nid, emitSig) {
        // Destruir listener de onClosed — emite solo si había entrada
        var conn = liveConns[nid]
        if (conn) {
            try { conn.destroy() } catch(e) {}
            delete liveConns[nid]
            liveConnsChanged()
        }

        var notif = liveObjects[nid]
        if (notif) {
            _keepDismissedTracked(nid, notif)
            delete liveObjects[nid]
            liveObjectsChanged()
        }

        if (emitSig) {
            _addDismissed(nid, true)
        }

        // Limpiar timestamp persistido
        var nidKey = String(nid)
        var changed = false
        if (_persistedTs[nidKey] !== undefined) {
            delete _persistedTs[nidKey]
            changed = true
        }
        if (changed) {
            _persistedTsChanged()
            _saveTs()
        }

        // Quitar del modelo visual
        for (var i = 0; i < storedModel.count; i++) {
            if (String(storedModel.get(i).notifId) === String(nid)) {
                storedModel.remove(i, 1)
                break
            }
        }
        // Invalidar caches de índice (la remove desplaza índices posteriores)
        delete root._storeIdxCache[String(nid)]
        delete root._osdIdxCache[String(nid)]

        if (emitSig) { removeFromOsd(nid); osdItemRemoved(nid) }
    }

    // ── Descartar notif desde el popup (acción del usuario) ───────────────────
    function dismissNotif(nid) {
        if (nid === undefined || nid === null || nid === -1 || nid === "-1") return
        var targetId = parseInt(nid) || nid
        _addDismissed(targetId, true)

        var conn = liveConns[targetId] || liveConns[nid]
        if (conn) conn._dismissing = true

        var notifObj = liveObjects[targetId] || liveObjects[nid]
        if (notifObj && notifObj.tracked) {
            try { notifObj.dismiss() } catch(e) {}
        }

        _removeInternal(targetId, true)
        removeFromOsd(targetId)
    }

    // ── Descartar grupo de notificaciones en lote ─────────────────────────────
    function dismissGroup(nids) {
        if (!nids || !Array.isArray(nids) || nids.length === 0) return
        root.isBatchDismissing = true
        try {
            for (var i = 0; i < nids.length; i++) {
                var nid = nids[i]
                if (nid === undefined || nid === null || nid === -1 || nid === "-1") continue
                var targetId = parseInt(nid) || nid
                _addDismissed(targetId, false)

                var conn = liveConns[targetId] || liveConns[nid]
                if (conn) conn._dismissing = true

                var notifObj = liveObjects[targetId] || liveObjects[nid]
                if (notifObj && notifObj.tracked) {
                    try { notifObj.dismiss() } catch(e) {}
                }

                _removeInternal(targetId, false)
                removeFromOsd(targetId)
                osdItemRemoved(targetId)
            }
            root._saveTs()
        } finally {
            root.isBatchDismissing = false
        }
    }

    // ── Limpiar todas las notificaciones ──────────────────────────────────────
    function clearAll() {
        // Marcar _dismissing en TODOS los listeners para evitar reentrancia
        // por onClosed síncrono durante dismiss(). No hacemos target=null para
        // que los objetos C++ sigan vivos hasta que dismiss() termine.
        for (var k2 in liveConns) {
            liveConns[k2]._dismissing = true
        }

        // Snapshot de keys para iteración estable
        var keys = Object.keys(liveObjects)
        for (var i = 0; i < keys.length; i++) {
            var k = keys[i]
            var nid = parseInt(k)
            _addDismissed(nid, false)
            var notifObj = liveObjects[k]
            if (notifObj && notifObj.tracked) {
                try { notifObj.dismiss() } catch(e) {}
            }
        }

        // Limpiar listeners después de dismiss
        for (var k2 in liveConns) {
            try { liveConns[k2].destroy() } catch(e) {}
        }
        liveConns   = {}
        storedModel.clear()
        liveObjects   = {}

        for (var dk in _dismissedTracked) {
            var dn = _dismissedTracked[dk]
            if (dn && dn.tracked) {
                try { dn.tracked = false } catch(e) {}
            }
        }
        _dismissedTracked = {}
        _dismissedTrackedKeys = []

        _persistedTs  = ({})
        _saveTs()
        unreadCount   = 0
    }

    // ── Invocar una acción (desde el OSD o el popup) ──────────────────────────
    // Busca la acción por identifier, la invoca por D-Bus, y limpia el store.
    function invokeAction(nid, identifier) {
        var notif = liveObjects[nid]
        _addDismissed(nid, false)
        if (!notif) { _removeInternal(nid, false); return }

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

        if (notif && notif.tracked) {
            // resident=true → no cerrar D-Bus (spec §8: notif sobrevive a la acción)
            // Solo descartamos si no es residente, o si nadie invocó una acción.
            if (!notif.resident || !invoked) {
                try { notif.dismiss() } catch(e) {}
            }
        }
        // Si es residente, quitar solo del OSD pero mantener en el store/liveObjects
        // para que el usuario pueda seguir interactuando desde el popup.
        if (notif && notif.resident && invoked) {
            removeFromOsd(nid)
        } else {
            _removeInternal(nid, false)
            removeFromOsd(nid)
        }
    }

    // ── Componente: listener de cierre D-Bus ──────────────────────────────────
    // Una instancia por notif activa; se destruye en _removeInternal.
        Component {
            id: closeConnComp
            Connections {
                property var targetNotif: null
                property int nid: -1
                property bool _dismissing: false

                function onClosed() {
                    if (!_dismissing) root._removeInternal(nid, true)
                }

                target: targetNotif
            }
        }

    // ─────────────────────────────────────────────────────────────────────────
    // HELPERS DE EXTRACCIÓN (consolidados — antes duplicados en OSD/Applet)
    // ─────────────────────────────────────────────────────────────────────────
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

    // ─────────────────────────────────────────────────────────────────────────
    // TIMERS DE AUTO-DISMISS DEL OSD
    // ─────────────────────────────────────────────────────────────────────────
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
    function freezeOsdTimer(nid)       { cancelOsdTimer(nid) }
    function unfreezeOsdTimer(nid, ms) { scheduleOsdTimer(nid, ms) }
    function osdTimerUsedDefault(nid)  { return !!_osdUsedDefault[nid] }

    Component {
        id: _osdTimerComp
        Timer {
            property int targetId: -1
            running: true
            repeat:  false
            onTriggered: { root.removeFromOsd(targetId); destroy() }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // GESTIÓN DEL MODELO OSD
    // ─────────────────────────────────────────────────────────────────────────

    // addToOsd: inserta/actualiza una pill en el OSD. Solo se llama si !DND.
    //
    // Orden de inserción depende de la posición del panel:
    //   barAtBottom=false (default): insert(0)  → nueva pill al TOP   de la lista
    //                                              la lista crece hacia abajo desde el panel
    //   barAtBottom=true:            append()   → nueva pill al BOTTOM de la lista
    //                                              la lista crece hacia arriba desde el panel
    // Esto garantiza que la pill nueva siempre aparezca adyacente al panel,
    // y que la animación de entrada salga desde detrás del panel en ambos casos.
    function addToOsd(notif, adData) {
        var bottom = BarStyleConfig.barAtBottom
        // Actualización en-lugar (replace-id): no destruye el delegate.
        for (var i = 0; i < _osdModel.count; i++) {
            if (_osdModel.get(i).notifId === notif.id) {
                _osdModel.setProperty(i, "summary",       notif.summary        || "")
                _osdModel.setProperty(i, "bodyRaw",       notif.body           || "")
                _osdModel.setProperty(i, "bodyPlain",     stripHtml(notif.body || ""))
                _osdModel.setProperty(i, "progressValue", extractProgress(notif))
                _osdModel.setProperty(i, "imgSrc",        extractImage(notif))
                _osdModel.setProperty(i, "appIcon",       resolveIcon(notif))
                _osdModel.setProperty(i, "actionButtons", JSON.stringify(adData.buttons || []))
                if (notif.urgency !== 2) {
                    var ms = notif.expireTimeout
                    if (ms === 0) return   // never expire
                    var usedDef = (ms < 0)
                    if (usedDef) ms = NotifOsdConfig.defaultExpireMs
                    scheduleOsdTimer(notif.id, ms, usedDef)
                }
                return
            }
        }
        // Notif nueva: expulsar la más vieja si se supera el límite.
        if (_osdModel.count >= NotifOsdConfig.maxVisible) {
            // barAtBottom: la más vieja está en index 0 (top de lista = lejos del panel)
            // barAtTop:    la más vieja está en el último índice (bottom de lista)
            var evictIdx = bottom ? 0 : (_osdModel.count - 1)
            var oldId = _osdModel.get(evictIdx).notifId
            _osdModel.remove(evictIdx, 1)
            cancelOsdTimer(oldId)
            osdItemRemoved(oldId)
        }
        var entry = {
            "notifId":           notif.id,
            "appName":           notif.appName              || "",
            "appIcon":           resolveIcon(notif),
            "summary":           notif.summary              || "",
            "bodyRaw":           notif.body                 || "",
            "bodyPlain":         stripHtml(notif.body       || ""),
            "urgency":           (notif.urgency != null) ? notif.urgency : 1,
            "imgSrc":            extractImage(notif),
            "progressValue":     extractProgress(notif),
            "defaultIdentifier": adData.defaultIdentifier,
            "actionButtons":     JSON.stringify(adData.buttons)
        }
        if (bottom) {
            _osdModel.append(entry)   // nueva pill al final → cerca del panel abajo
        } else {
            _osdModel.insert(0, entry) // nueva pill al inicio → cerca del panel arriba
        }
    }

    // removeFromOsd: quita la pill del OSD SIN llamar D-Bus dismiss.
    // El objeto D-Bus sigue vivo en el store para acciones desde el popup.
    function removeFromOsd(nid) {
        cancelOsdTimer(nid)
        var d = Object.assign({}, _osdUsedDefault);  delete d[nid];  _osdUsedDefault = d
        for (var i = 0; i < _osdModel.count; i++) {
            if (String(_osdModel.get(i).notifId) === String(nid)) {
                _osdModel.remove(i, 1)
                osdItemRemoved(nid)
                break
            }
        }
        delete root._osdIdxCache[String(nid)]

        if (!root._isInStoredModel(nid)) {
            root._removeInternal(nid, false)
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // ─────────────────────────────────────────────────────────────────────────
    // AUTO-DND: Detección reactiva en tiempo real vía Hyprland.focusedWorkspace.hasFullscreen
    // ─────────────────────────────────────────────────────────────────────────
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

    // ─────────────────────────────────────────────────────────────────────────
    // DND POR GRABACIÓN: Ocultar OSD y suprimir toasts mientras se graba pantalla
    // ─────────────────────────────────────────────────────────────────────────
    readonly property bool isRecordingMuted: NotifOsdConfig.dndWhileRecording && RecordingState.recording

    onIsRecordingMutedChanged: {
        if (isRecordingMuted) {
            // Expulsar pills actualmente visibles en el OSD para que no salgan en la grabación
            while (_osdModel.count > 0) {
                var nid = _osdModel.get(0).notifId
                removeFromOsd(nid)
            }
        }
    }

    Component.onCompleted: {
        dndReadProcess.running = true
        if (NotifOsdConfig.autoDndEnabled) {
            root.doNotDisturb = root.activeWorkspaceHasFullscreen
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TIMER DE POLLING — storedModel (para el Applet)
    //
    // Problema raíz: Quickshell actualiza el objeto C++ Notification en-lugar
    // cuando llega un --replace-id, sin re-emitir onNotification. El ListModel
    // conserva el snapshot inicial y los delegates del Applet nunca ven nuevos
    // valores.
    //
    // Solo polea cuando hay al menos una notif con barra de progreso activa
    // (progressValue >= 0). Apps de progreso (descargas, copia, etc.) usan
    // --replace-id; el resto solo cambia summary/body al insertarse y NO se
    // mutan en lugar después, así que no requieren polling.
    // ─────────────────────────────────────────────────────────────────────────
    // Actualizado imperativamente en onLiveObjectsChanged para evitar que QML
    // cree una dependencia reactiva sobre notif.hints (propiedad C++ viva que
    // cambia frecuentemente), lo que causaba RangeError: Maximum call stack
    // size exceeded en cada actualización de una barra de progreso.
    property bool _hasProgressNotif: false
    // Actualizado imperativamente para evitar que el OSD cree una dependencia
    // reactiva sobre Object.keys(liveObjects) — patrón idéntico a _hasProgressNotif.
    property bool _hasLiveNotifs: false

    // ── Caches de índice nid→posición para el pollingTimer ──────────────────
    // Evitan la búsqueda lineal O(L×(S+O)) cada 100 ms: en estado estable cada
    // nid se resuelve en O(1) vía cache; si el índice cacheado apunta a una
    // entrada cuyo notifId ya no coincide (tras un remove que desplazó), cae
    // a búsqueda lineal para ese tick y re-cachea. Auto-invalidación segura.
    property var _storeIdxCache: ({})
    property var _osdIdxCache:   ({})

    onLiveObjectsChanged: {
        var keys = Object.keys(liveObjects)
        _hasLiveNotifs = keys.length > 0
        var hasProgress = false
        for (var i = 0; i < keys.length; i++) {
            var n = liveObjects[keys[i]]
            if (n && extractProgress(n) >= 0) { hasProgress = true; break }
        }
        _hasProgressNotif = hasProgress
    }

    // ─────────────────────────────────────────────────────────────────────────
    // TIMER DE POLLING UNIFICADO — storedModel + _osdModel
    //
    // Actualiza ambos modelos cuando hay objetos C++ vivos que cambian en-lugar
    // vía --replace-id (barras de progreso, body, summary).
    //
    // Condición de activación:
    //   • Hay al menos una notif con barra de progreso (para storedModel), O
    //   • Hay objetos vivos Y pills visibles en el OSD (para _osdModel)
    // ─────────────────────────────────────────────────────────────────────────
    Timer {
        id: pollingTimer
        interval: 100     // 10 fps — suficiente para una barra de progreso
        repeat:   true
        running:  root._hasProgressNotif || (root._hasLiveNotifs && _osdModel != null && _osdModel.count > 0)

        onTriggered: {
            var keys = Object.keys(root.liveObjects)
            for (var k = 0; k < keys.length; k++) {
                var nid   = parseInt(keys[k])
                var notif = root.liveObjects[nid]
                if (!notif) continue
                var nidKey = keys[k]

                // ── storedModel (con cache de índice) ─────────────────────
                var sIdx = root._storeIdxCache[nidKey]
                if (sIdx === undefined || sIdx >= storedModel.count || storedModel.get(sIdx).notifId !== nid) {
                    sIdx = -1
                    for (var j = 0; j < storedModel.count; j++) {
                        if (storedModel.get(j).notifId === nid) { sIdx = j; break }
                    }
                    if (sIdx >= 0) root._storeIdxCache[nidKey] = sIdx
                    else           delete root._storeIdxCache[nidKey]
                }
                if (sIdx >= 0) {
                    storedModel.setProperty(sIdx, "summary",       notif.summary || "")
                    storedModel.setProperty(sIdx, "bodyRaw",       notif.body    || "")
                    storedModel.setProperty(sIdx, "bodyPlain",     root.stripHtml(notif.body || ""))
                    storedModel.setProperty(sIdx, "progressValue", root.extractProgress(notif))
                }

                // ── _osdModel (con cache de índice) ───────────────────────
                var oIdx = root._osdIdxCache[nidKey]
                if (oIdx === undefined || oIdx >= _osdModel.count || _osdModel.get(oIdx).notifId !== nid) {
                    oIdx = -1
                    for (var i = 0; i < _osdModel.count; i++) {
                        if (_osdModel.get(i).notifId === nid) { oIdx = i; break }
                    }
                    if (oIdx >= 0) root._osdIdxCache[nidKey] = oIdx
                    else           delete root._osdIdxCache[nidKey]
                }
                if (oIdx >= 0) {
                    _osdModel.setProperty(oIdx, "summary",       notif.summary || "")
                    _osdModel.setProperty(oIdx, "bodyRaw",       notif.body    || "")
                    _osdModel.setProperty(oIdx, "bodyPlain",     root.stripHtml(notif.body || ""))
                    _osdModel.setProperty(oIdx, "progressValue", root.extractProgress(notif))
                }
            }
        }
    }

    // ─────────────────────────────────────────────────────────────────────────
    // INGESTA DE NOTIFICACIONES D-BUS
    //
    // Buffer de arranque: NotificationServer.keepOnReload re-entrega las notifs
    // vivas antes de que el JSON de timestamps haya cargado del disco. Sin buffer,
    // todas pasarían como "new" y se re-mostrarían en el OSD con timestamp actual.
    // ─────────────────────────────────────────────────────────────────────────
    property var _pendingNotifs: []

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
            if (!!notif.transient) {
                _removeInternal(notif.id, false)
            }
            return
        }

        addToOsd(notif, adData)

        // urgency=2 (Critical) nunca expira — spec §7
        if (notif.urgency === 2) return

        // expire_timeout=0 → nunca expirar (spec §9.1.2: "If 0, never expire")
        // expire_timeout=-1 → usar el default del servidor
        var ms = notif.expireTimeout
        if (ms === 0) return
        var usedDef = (ms < 0)
        if (usedDef) ms = NotifOsdConfig.defaultExpireMs
        scheduleOsdTimer(notif.id, ms, usedDef)
    }

    // Flush del buffer cuando los timestamps terminan de cargar
    onTsLoadedChanged: {
        if (!tsLoaded) return
        var arr = _pendingNotifs
        _pendingNotifs = []
        for (var i = 0; i < arr.length; i++) _processNotif(arr[i])
    }

    // ── Receptor D-Bus ────────────────────────────────────────────────────────
    // NOTA: NotificationServer requiere Scope o subclase. Singleton extiende
    // Scope en Quickshell, por lo que debería funcionar. Si no, usar plan B:
    // mantener el bloque en NotificationOsd y llamar _processNotif() desde allí.
    NotificationServer {
        keepOnReload:        true
        actionsSupported:    true
        bodySupported:       true
        bodyMarkupSupported: true
        bodyImagesSupported: true
        imageSupported:      true

        onNotification: function(notif) {
            notif.tracked = true
            if (!root.tsLoaded) {
                root._pendingNotifs.push(notif)
                return
            }
            root._processNotif(notif)
        }
    }

    // ── Limpieza al destruir el singleton (evita orfanatos en soft-reload) ──
    Component.onDestruction: {
        if (dndFileWatcher.running)         dndFileWatcher.running         = false
        if (pidCheckProc.running)           pidCheckProc.running           = false
        if (dndReadProcess.running)         dndReadProcess.running         = false
        if (dndWriteProcess.running)        dndWriteProcess.running        = false
        if (dndNotifyProcess.running)       dndNotifyProcess.running       = false
        if (dndWatcherRestartTimer.running) dndWatcherRestartTimer.stop()
        if (pollingTimer.running)           pollingTimer.stop()
    }
}
