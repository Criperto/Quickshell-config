// StorageInfo.qml — proveedor de datos de almacenamiento físico.
//
// Lee df + lsblk para obtener uso por disco físico (no por partición),
// agregando todas las particiones montadas de cada disco físico.
// Cumple XDG/freedesktop: usa solo util-linux estándar (df, lsblk),
// sin privilegios root, sin hardcodear rutas de usuario.
//
// Carga lazy + cache: refresh() re-corre los procesos. Los datos
// persisten en el singleton toda la sesión del shell (cache).
// La vista StorageManager.qml llama refresh() en Component.onCompleted
// (se dispara cada vez que el usuario abre el módulo en ConfigApp).

pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import CripertoShell 1.0

Singleton {
    id: root

    property var rootDisk: null
    property var secondaryDisks: []

    property bool _refreshing: false
    property bool _destroyed: false

    function refresh() {
        if (root._refreshing) return
        root._refreshing = true
        root._dfReady = false
        root._lsblkReady = false
        // NOTA: _xdgSnapshotTaken NO se resetea acá — el snapshot del valor
        // original debe sobrevivir entre aperturas del panel, sino "reset"
        // deja de volver al valor real de antes del primer cambio.
        // Matar explícitamente cualquier instancia previa antes de relanzar
        // (asignar true sobre true no hace nada en QML).
        dfProc.running = false
        lsblkProc.running = false
        dfRestartTimer.restart()
        lsblkRestartTimer.restart()
        root._syncXdgDirs()
        refreshTimeout.restart()
        // Mostrar spinner mientras llega el primer resultado del polling
        if (root.removablePolling) {
            root._removableLoading = true
            _restartRemovable()
        }
    }

    // Safety timer: fuerza merge si un proceso nunca responde
    Timer {
        id: refreshTimeout
        interval: 3000
        repeat: false
        onTriggered: {
            root._dfReady = true
            root._lsblkReady = true
            root._merge()
            root._refreshing = false
        }
    }

    // Timers de reinicio corto para dfProc/lsblkProc, mismo patrón que
    // removableRestartTimer: garantiza matar cualquier instancia colgada
    // antes de lanzar una nueva. Sin esto, asignar running=true sobre un
    // proceso ya corriendo no hace nada en QML.
    Timer {
        id: dfRestartTimer
        interval: 50
        repeat: false
        onTriggered: dfProc.running = true
    }
    Timer {
        id: lsblkRestartTimer
        interval: 50
        repeat: false
        onTriggered: lsblkProc.running = true
    }

    // Internos

    property var _disks: []
    property var _usedMap: ({})
    property bool _dfReady: false
    property bool _lsblkReady: false

    // Process: df (uso por partición, en bytes)
    // Pedimos SOLO source y used para evitar el problema de parseo
    // cuando el mountpoint (columna target) contiene espacios.
    // El mountpoint lo obtenemos desde lsblk (ver lsblkProc abajo).
    Process {
        id: dfProc
        running: false
        command: ["sh", "-c",
            "LC_ALL=C df -B1 --output=source,used 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                var map = ({})
                var lines = text.split("\n")
                for (var i = 1; i < lines.length; i++) {  // skip header localizado
                    var line = lines[i].trim()
                    if (line === "") continue
                    var cols = line.split(/\s+/)
                    if (cols.length < 2) continue
                    var source = cols[0]
                    if (source.indexOf("/dev/") !== 0) continue
                    // key = nombre simple ("vg-root" en LVM, "sda1" en plano)
                    // para que matchee con el NAME de lsblk.
                    var name = source.split("/").pop()
                    var used = Number(cols[1]) || 0
                    map[name] = used
                }
                root._usedMap = map
                root._dfReady = true
                root._merge()
            }
        }
    }

    // Aplanar el árbol de lsblk recursivamente. Devuelve SOLO los nodos
    // que tienen un mountpoint real (no vacío, no [SWAP]), sin importar
    // el type intermedio (part, crypt, lvm, raid, etc.). Esto hace que
    // un / sobre LUKS (disk→part→crypt→mount) o sobre LVM
    // (disk→part→lvm→mount) funcione sin cambios.
    // Si includeWhole es true, también incluye el nodo raíz si tiene
    // mountpoint (caso raro: disco entero con filesystem).
    function _extractMountpoints(node) {
        var out = []
        if (Array.isArray(node.mountpoints)) {
            for (var i = 0; i < node.mountpoints.length; i++) {
                var m = node.mountpoints[i]
                if (m && typeof m === "string" && m !== "" && m.indexOf("[SWAP]") !== 0) {
                    if (out.indexOf(m) === -1) out.push(m)
                }
            }
        }
        var mp = node.mountpoint || ""
        if (mp !== "" && mp.indexOf("[SWAP]") !== 0 && out.indexOf(mp) === -1) {
            out.push(mp)
        }
        return out
    }

    function _flattenLeaves(node, includeWhole) {
        var leaves = []
        if (includeWhole && _extractMountpoints(node).length > 0) {
            leaves.push(node)
        }
        var children = node.children || []
        for (var i = 0; i < children.length; i++) {
            var child = children[i]
            if (_extractMountpoints(child).length > 0) {
                leaves.push(child)
            }
            // seguir bajando para encontrar más mountpoints profundos
            leaves = leaves.concat(_flattenLeaves(child, false))
        }
        return leaves
    }

    // Process: lsblk (árbol de discos y particiones, en bytes)
    Process {
        id: lsblkProc
        running: false
        command: ["sh", "-c",
            "LC_ALL=C lsblk -J -b -o NAME,SIZE,TYPE,RM,LABEL,MODEL,MOUNTPOINT,MOUNTPOINTS,TRAN,ROTA,PARTLABEL 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var arr = JSON.parse(text).blockdevices || []
                    var disks = []
                    for (var i = 0; i < arr.length; i++) {
                        var blk = arr[i]
                        if (blk.type !== "disk") continue
                        if (blk.rm === true || blk.rm === 1 || blk.rm === "1") continue
                        var dname = blk.name || ""
                        if (dname.indexOf("zram") === 0) continue
                        if (dname.indexOf("loop") === 0) continue

                        var diskModel = (blk.model || "").trim()
                        var diskTransport = blk.tran || ""
                        var diskIsSSD = blk.rota === false || blk.rota === 0 || blk.rota === "0"
                        var diskTotalBytes = Number(blk.size) || 0
                        var diskLabel = blk.partlabel || blk.label || ""

                        var partitions = []
                        // Bajar recursivamente por el árbol (LVM, LUKS, RAID, etc.)
                        var leaves = _flattenLeaves(blk, true)
                        for (var j = 0; j < leaves.length; j++) {
                            var leaf = leaves[j]
                            var mps = _extractMountpoints(leaf)
                            partitions.push({
                                partName: leaf.name || "",
                                mountpoint: mps[0] || "",
                                mountpoints: mps,
                                label: leaf.label || leaf.partlabel || ""
                            })
                        }

                        disks.push({
                            name: dname,
                            label: diskLabel,
                            model: diskModel,
                            transport: diskTransport,
                            isSSD: diskIsSSD,
                            totalBytes: diskTotalBytes,
                            partitions: partitions
                        })
                    }
                    root._disks = disks
                } catch (e) {
                    console.warn("[StorageInfo] lsblk parse error:", e)
                    root._disks = []
                }
                root._lsblkReady = true
                root._merge()
            }
        }
    }

    // Merge: combina df + lsblk
    function _merge() {
        if (!root._dfReady || !root._lsblkReady) return
        refreshTimeout.stop()

        var main = null
        var sec = []

        for (var i = 0; i < root._disks.length; i++) {
            var disk = root._disks[i]
            var usedBytes = 0
            var mountpoints = []

            for (var j = 0; j < disk.partitions.length; j++) {
                var p = disk.partitions[j]
                if (root._usedMap[p.partName] !== undefined) {
                    usedBytes += root._usedMap[p.partName]
                }
                var pMps = p.mountpoints || (p.mountpoint !== "" ? [p.mountpoint] : [])
                for (var k = 0; k < pMps.length; k++) {
                    if (mountpoints.indexOf(pMps[k]) === -1) {
                        mountpoints.push(pMps[k])
                    }
                }
            }

            if (mountpoints.length === 0 && usedBytes === 0) continue

            var usePercent = disk.totalBytes > 0
                ? Math.min(100, Math.round(usedBytes / disk.totalBytes * 100))
                : 0

            var displayName = disk.label || disk.model || disk.name
            var obj = {
                device: "/dev/" + disk.name,
                displayName: displayName,
                model: disk.model,
                transport: disk.transport,
                isSSD: disk.isSSD,
                mountpoint: mountpoints[0] || "",
                mountpoints: mountpoints,
                totalBytes: disk.totalBytes,
                usedBytes: usedBytes,
                availBytes: Math.max(0, disk.totalBytes - usedBytes),
                usePercent: usePercent
            }

            var isRoot = mountpoints.indexOf("/") >= 0
            if (isRoot) {
                main = obj
            } else {
                sec.push(obj)
            }
        }

        root.rootDisk = main
        root.secondaryDisks = sec
        root._dfReady = false
        root._lsblkReady = false
        root._disks = []
        root._usedMap = ({})
        root._refreshing = false
    }

    // XDG User Dirs
    readonly property var _xdgKeys: [
        { key: "DESKTOP",     icon: "monitor.svg",    labelKey: "config.storage.xdg.desktop" },
        { key: "DOCUMENTS",   icon: "docs.svg",        labelKey: "config.storage.xdg.documents" },
        { key: "DOWNLOAD",    icon: "download.svg",    labelKey: "config.storage.xdg.download" },
        { key: "PICTURES",    icon: "image.svg",        labelKey: "config.storage.xdg.pictures" },
        { key: "MUSIC",       icon: "music-note.svg",  labelKey: "config.storage.xdg.music" },
        { key: "VIDEOS",      icon: "videocam.svg",    labelKey: "config.storage.xdg.videos" },
        { key: "TEMPLATES",   icon: "docs.svg",        labelKey: "config.storage.xdg.templates" },
        { key: "PUBLICSHARE", icon: "folder.svg",      labelKey: "config.storage.xdg.publicshare" }
    ]

    property var xdgDirs: []
    property var _xdgParsed: ({})

    Connections {
        target: ConfigIO
        function onXdgDirsChanged() {
            root._syncXdgDirs()
        }
    }

    function _syncXdgDirs(overrideDirs) {
        var dirs = overrideDirs || ConfigIO.xdgDirs || ({})
        var home = Quickshell.env("HOME") || ""
        root._xdgParsed = dirs

        if (!root._xdgSnapshotTaken && Object.keys(dirs).length > 0) {
            var orig = {}
            for (var dk in dirs) {
                if (dirs[dk] && dirs[dk] !== home + "/" && dirs[dk] !== home) {
                    orig[dk] = dirs[dk]
                }
            }
            if (Object.keys(orig).length > 0) {
                root._xdgOriginals = orig
                root._xdgSnapshotTaken = true
            }
        }

        var list = []
        var keys = root._xdgKeys
        for (var k = 0; k < keys.length; k++) {
            var xk = keys[k]
            var resolved = dirs[xk.key] || ""
            var resolvedDefault = root.getXdgDefault(xk.key)
            list.push({
                key: xk.key,
                labelKey: xk.labelKey,
                icon: xk.icon,
                path: resolved,
                defaultPath: resolvedDefault
            })
        }
        root.xdgDirs = list
    }

    function resetXdgDir(key) {
        // Preferencia: valor original de esta sesión (snapshot tomado al
        // primer parseo de user-dirs.dirs), si existe. Si no hay snapshot
        // todavía, fallback al default estándar (getXdgDefault) para no
        // dejar al usuario sin acción posible.
        var orig = root._xdgOriginals[key]
        if (orig !== undefined && orig !== "") {
            root.setXdgDir(key, orig)
        } else {
            var def = root.getXdgDefault(key)
            if (def) root.setXdgDir(key, def)
        }
    }

    property var _xdgOriginals: ({})
    property bool _xdgSnapshotTaken: false

    function getXdgDefault(key) {
        var home = Quickshell.env("HOME") || ""
        switch (key) {
            case "DESKTOP":     return home + "/Desktop"
            case "DOCUMENTS":   return home + "/Documents"
            case "DOWNLOAD":    return home + "/Downloads"
            case "PICTURES":    return home + "/Pictures"
            case "MUSIC":       return home + "/Music"
            case "VIDEOS":      return home + "/Videos"
            case "TEMPLATES":   return home + "/Templates"
            case "PUBLICSHARE": return home + "/Public"
            default:            return home
        }
    }

    function setXdgDir(key, newPath) {
        var home = Quickshell.env("HOME") || ""
        var stored = newPath.startsWith(home)
            ? newPath.replace(home, "$HOME")
            : newPath
        var raw = ConfigIO.userDirsFile.text() || ""
        var search = "XDG_" + key + "_DIR="
        var newLine = search + "\"" + stored + "\""
        if (raw.indexOf(search) >= 0) {
            raw = raw.replace(new RegExp(search + "\"[^\"]*\"", ""), newLine)
        } else {
            raw = raw.trimEnd() + "\n" + newLine + "\n"
        }
        ConfigIO.userDirsFile.setText(raw)
        xdgUpdateKey = key
        xdgUpdatePath = newPath
        xdgUpdateProc.running = false
        xdgUpdateProc.running = true
        var updatedDirs = Object.assign({}, root._xdgParsed || {})
        updatedDirs[key] = newPath
        root._syncXdgDirs(updatedDirs)
    }

    property string xdgUpdateKey: ""
    property string xdgUpdatePath: ""

    Process {
        id: xdgUpdateProc
        running: false
        // Array de argumentos: NO usar sh -c, evita command injection
        // y problemas con paths que contienen espacios.
        command: ["xdg-user-dirs-update", "--set",
            root.xdgUpdateKey, root.xdgUpdatePath]
    }

    // Removable Disks
    property var removableDisks: []
    property bool removablePolling: false
    // True desde que el polling arranca hasta el primer parse exitoso.
    // La UI lo usa para mostrar un spinner ("cargando…") los primeros segundos.
    property bool _removableLoading: false
    // Cuenta cuántos dispositivos están sin mountpoint en el último parseo.
    // Si > 0, el timer principal se acelera (1s) hasta que se monten o desaparezcan.
    property int _removablePending: 0
    // Cuántos parseos consecutivos llevan dispositivos pendientes.
    // Si supera el umbral, vuelve al intervalo lento aunque siga pendiente
    // (P2-3: no quemar CPU en un disco que no se va a montar nunca).
    property int _pendingTicks: 0
    // Set de device names ya montados (para detectar cambios)
    property var _lastMounted: ({})
    // Activar logging verboso de polling/parse para troubleshooting.
    // Los logs de ERROR (parse error, eject error) NO respetan este flag.
    property bool _debug: false

    Process {
        id: removableProc
        running: false
        command: ["sh", "-c",
            "echo '___RUN_BEGIN___'; df -B1 --output=source,used 2>/dev/null; " +
            "echo '---SPLIT---'; " +
            "lsblk -J -b -o NAME,SIZE,TYPE,RM,MOUNTPOINT,LABEL,MODEL,TRAN,ROTA,PARTLABEL 2>/dev/null; " +
            "echo '---SPLIT---'; " +
            // Fuente auxiliar: cat /proc/mounts para mountpoints aunque lsblk
            // no los haya capturado todavía (timing del automounter).
            "cat /proc/mounts 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                root._removableInFlight = false
                root._removableSkipCount = 0
                root._parseRemovable(text)
            }
        }
        onRunningChanged: {
            // Si pasó de true→false SIN disparar onStreamFinished (sin
            // stdout, ej. el proceso falló o no produjo salida), bajamos
            // el flag para que el próximo _restartRemovable() no quede
            // esperando eternamente.
            if (!running) root._removableInFlight = false
        }
    }

    Timer {
        id: removableRestartTimer
        interval: 50
        repeat: false
        onTriggered: {
            if (root._debug) console.log("[storage] removableProc.running = true")
            removableProc.running = true
        }
    }

    // Flag: true entre el lanzamiento de removableProc y onStreamFinished
    // (o onRunningChanged(false) si falló sin stdout). Sirve para que
    // _restartRemovable() no mate un proceso que todavía está corriendo
    // en un disco lento (P2-2).
    property bool _removableInFlight: false
    // Contador de ticks "saltados" porque el proceso estaba corriendo.
    // Si supera el umbral, forzamos kill de todos modos (defensa contra
    // un disco que jamás responde).
    property int _removableSkipCount: 0

    function _restartRemovable() {
        if (root._debug) console.log("[storage] _restartRemovable called, pending="
            + root._removablePending + ", inFlight=" + root._removableInFlight)
        if (removableProc.running && root._removableInFlight) {
            // Proceso anterior todavía corriendo. Si saltamos pocos ticks,
            // esperar; si saltamos muchos, matar de todos modos.
            root._removableSkipCount++
            if (root._removableSkipCount < 5) {
                if (root._debug) console.log("[storage] skip (slow disk), count="
                    + root._removableSkipCount)
                return  // el tick actual no hace nada; el próximo reintenta
            }
            console.warn("[storage] killing slow process after "
                + root._removableSkipCount + " skips")
        }
        // Caso normal: matar y relanzar via timer
        root._removableSkipCount = 0
        root._removableInFlight = true
        removableProc.running = false
        removableRestartTimer.restart()
    }

    Timer {
        id: removableTimer
        // Acelera a 1s si hay dispositivos pendientes de montar;
        // vuelve a 3s cuando todos están montados.
        // Si llevan mucho tiempo pendientes (_pendingTicks > 10), vuelve
        // al intervalo lento igualmente (P2-3: no spammear CPU eternamente
        // por un dispositivo que no se va a montar nunca: LUKS sin
        // desbloquear, SD vacía, etc.).
        interval: (root._removablePending > 0 && root._pendingTicks < 10)
            ? 1000 : 3000
        repeat: true
        running: root.removablePolling
        triggeredOnStart: true
        onIntervalChanged: {
            // Forzar reinicio para que el nuevo intervalo tome efecto YA,
            // no en el próximo tick con el viejo intervalo.
            if (running) {
                if (root._debug) console.log("[storage] interval changed to " + interval
                    + "ms, restarting timer")
                restart()
            }
        }
        onTriggered: {
            if (root._debug) console.log("[storage] removableTimer tick (interval=" + interval
                + "ms, pending=" + root._removablePending
                + ", pendingTicks=" + root._pendingTicks + ")")
            _restartRemovable()
        }
    }

    function startRemovablePolling() {
        if (root._debug) console.log("[storage] startRemovablePolling")
        root.removablePolling = true
        // Mostrar spinner inmediatamente; se apaga al primer parse exitoso
        root._removableLoading = true
        _restartRemovable()
    }

    function stopRemovablePolling() {
        if (root._debug) console.log("[storage] stopRemovablePolling")
        root.removablePolling = false
        removableTimer.stop()
        if (removableProc.running) removableProc.running = false
    }

    function _parseRemovable(text) {
        if (root._debug) console.log("[storage] _parseRemovable start (text len=" + text.length + ")")
        var marker = "___RUN_BEGIN___"
        var runStart = text.lastIndexOf(marker)
        if (runStart < 0) {
            console.warn("[storage] no RUN_BEGIN marker found")
            return
        }
        var runText = text.substring(runStart + marker.length)
        var parts = runText.split("---SPLIT---")
        if (parts.length < 2) {
            console.warn("[storage] expected 3 SPLIT parts, got " + parts.length)
            return
        }

        var dfPart = parts[0] || ""
        var lsblkPart = parts[1] || ""
        var mountsPart = parts[2] || ""

        // 1) Parsear df → usedMap
        //    key = nombre simple (source.split("/").pop()) para que matchee
        //    con el NAME de lsblk (LVM: "vg-root", plano: "sda1").
        var usedMap = {}
        var dfLines = dfPart.split("\n")
        for (var i = 1; i < dfLines.length; i++) {
            var line = dfLines[i].trim()
            if (line === "") continue
            var cols = line.split(/\s+/)
            if (cols.length < 2) continue
            var src = cols[0]
            if (src.indexOf("/dev/") !== 0) continue
            usedMap[src.split("/").pop()] = Number(cols[1]) || 0
        }
        if (root._debug) console.log("[storage] usedMap keys: " + Object.keys(usedMap).join(","))

        // 2) Parsear /proc/mounts → mountMap (device → mountpoint)
        //    Esta es la fuente auxiliar: aunque lsblk aún no haya capturado
        //    el mountpoint, /proc/mounts lo tendrá en cuanto udisks monte.
        var mountMap = {}
        var mountLines = mountsPart.split("\n")
        for (var m = 0; m < mountLines.length; m++) {
            var mline = mountLines[m].trim()
            if (mline === "") continue
            // formato: /dev/sdb1 /media/user/KINGSTON vfat rw,...
            var mcols = mline.split(/\s+/)
            if (mcols.length < 2) continue
            var mdev = mcols[0]
            var mmount = mcols[1]
            if (mdev.indexOf("/dev/") !== 0) continue
            // Evitar superposiciones: si ya hay, no pisar (suele ser el mismo)
            if (!mountMap[mdev.replace("/dev/", "")]) {
                mountMap[mdev.replace("/dev/", "")] = mmount
            }
        }
        if (root._debug) console.log("[storage] mountMap: " + JSON.stringify(mountMap))

        // 3) Parsear lsblk y construir lista
        // IMPORTANTE: una entrada por DISCO, no por partición. Las particiones
        // se agregan (usedBytes suma, mountpoints se concatenan, etc.).
        // Así un USB con Ventoy (sdc1 = data + sdc2 = EFI) aparece UNA vez.
        var arr = []
        try {
            arr = JSON.parse(lsblkPart).blockdevices || []
        } catch (e) {
            console.warn("[storage] lsblk JSON parse error:", e.message)
            root.removableDisks = []
            root._removablePending = 0
            root._pendingTicks = 0
            root._removableLoading = false
            return
        }
        var list = []
        var pending = 0
        for (var j = 0; j < arr.length; j++) {
            var blk = arr[j]
            if (blk.type !== "disk") continue
            if (blk.rm !== true && blk.rm !== 1 && blk.rm !== "1") continue
            var dname = blk.name || ""
            if (dname.indexOf("zram") === 0) continue
            if (dname.indexOf("loop") === 0) continue

            var diskModel = (blk.model || "").trim()
            var diskTransport = blk.tran || ""
            var diskIsSSD = blk.rota === false || blk.rota === 0 || blk.rota === "0"
            var diskTotalBytes = Number(blk.size) || 0

            var children = blk.children || []

            // Acumular info de todas las particiones/particiones del disco
            var usedBytes = 0
            var mountpoints = []
            var labels = []
            var anyMounted = false
            var allMounted = true

            // Caso A: el disco entero tiene filesystem (sin tabla de particiones)
            var blkMount = blk.mountpoint || ""
            if (blkMount === "") blkMount = mountMap[dname] || ""
            if (blkMount !== "" && blkMount.indexOf("[SWAP]") !== 0) {
                usedBytes += usedMap[dname] || 0
                mountpoints.push(blkMount)
                if (blk.label) labels.push(blk.label)
                anyMounted = true
            } else if (children.length === 0) {
                // disco sin particiones y sin mount: no mostrar
                continue
            } else {
                if (blkMount === "") allMounted = false
            }

            // Caso B: el disco tiene particiones (recursivo: LVM/LUKS/RAID)
            // Usamos el mismo _flattenLeaves que lsblkProc para no
            // perder mountpoints profundos (ej. un USB con LUKS).
            var leaves = _flattenLeaves(blk, false)
            for (var ci = 0; ci < leaves.length; ci++) {
                var child = leaves[ci]
                var cname = child.name || ""
                var cmount = child.mountpoint || ""
                if (cmount === "") cmount = mountMap[cname] || ""
                if (cmount.indexOf("[SWAP]") === 0) continue

                var cbytes = usedMap[cname] || 0
                usedBytes += cbytes

                if (cmount !== "") {
                    mountpoints.push(cmount)
                    anyMounted = true
                    if (child.label) labels.push(child.label)
                } else {
                    allMounted = false
                }
            }

            // Si no se montó NADA, el disco sigue "pendiente"
            // (el automounter todavía no terminó o no va a montar)
            var isPending = !anyMounted

            // Display name: primer label, o modelo, o nombre del disco
            var displayName = labels[0] || diskModel || dname

            var usePercent = diskTotalBytes > 0
                ? Math.min(100, Math.round(usedBytes / diskTotalBytes * 100))
                : 0

            if (isPending) pending++

            list.push({
                device: "/dev/" + dname,
                diskName: dname,
                displayName: displayName,
                model: diskModel,
                transport: diskTransport,
                isSSD: diskIsSSD,
                // Primer mountpoint (la UI lo muestra simple)
                mountpoint: mountpoints[0] || "",
                // Lista completa por si la UI quiere mostrarla después
                mountpoints: mountpoints,
                totalBytes: diskTotalBytes,
                usedBytes: usedBytes,
                availBytes: Math.max(0, diskTotalBytes - usedBytes),
                usePercent: usePercent,
                _pending: isPending
            })
        }
        root.removableDisks = list
        root._removablePending = pending
        // Acumular cuántos parseos llevan dispositivos pendientes.
        // Reset a 0 si ya no hay pendientes (montaje completado o
        // dispositivo removido).
        if (pending > 0) {
            root._pendingTicks++
        } else {
            root._pendingTicks = 0
        }
        root._removableLoading = false

        // Detectar nuevos montajes para log
        var mountedNow = {}
        for (var mi = 0; mi < list.length; mi++) {
            if (list[mi].mountpoint !== "") {
                mountedNow[list[mi].device] = list[mi].mountpoint
            }
        }
        for (var mk in mountedNow) {
            if (!root._lastMounted[mk]) {
                if (root._debug) console.log("[storage] NUEVO montaje detectado: " + mk
                    + " -> " + mountedNow[mk])
            }
        }
        for (var uk in root._lastMounted) {
            if (!mountedNow[uk]) {
                if (root._debug) console.log("[storage] Dispositivo desmontado: " + uk)
            }
        }
        root._lastMounted = mountedNow

        if (root._debug) console.log("[storage] parsed " + list.length + " removable, "
            + pending + " pending mount, list: " + JSON.stringify(
                list.map(function(d) { return ({
                    dev: d.device,
                    mp: d.mountpoint || "(none)",
                    pct: d.usePercent
                }) })))
    }

    function ejectDevice(diskName) {
        if (!diskName || !/^[a-zA-Z0-9_-]+$/.test(diskName)) {
            root.ejectError = "Invalid device name"
            return
        }
        ejectDiskName = diskName
        root.ejectError = ""  // limpiar error previo
        ejectProc.running = false
        ejectProc.running = true
    }

    property string ejectDiskName: ""
    // Mensaje de error del último eject (vacío si OK). La UI lo muestra
    // como toast o texto en rojo. Se limpia al iniciar un nuevo eject.
    property string ejectError: ""

    Process {
        id: ejectProc
        running: false
        command: ["sh", "-c",
            "for p in $(lsblk -lnpo NAME \"/dev/$1\" 2>/dev/null | tail -n +2); do " +
            "  [ -b \"$p\" ] && udisksctl unmount -b \"$p\" --no-user-interaction; " +
            "done; " +
            "udisksctl power-off -b \"/dev/$1\" --no-user-interaction",
            "_", root.ejectDiskName]
        stdout: StdioCollector {
            onStreamFinished: {
                if (root._destroyed) return
                var out = (text || "").trim()
                if (out.length > 0) {
                    // Si udisksctl escribió algo en stdout, generalmente es
                    // informativo ("Unmounted /dev/sda1."). No es error.
                    if (root._debug) console.log("[storage] eject stdout:", out)
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: {
                if (root._destroyed) return
                var err = (text || "").trim()
                if (err.length > 0) {
                    root.ejectError = err
                    console.warn("[storage] eject stderr:", err)
                }
            }
        }
        onExited: (code, status) => {
            if (!root._destroyed) removableProc.running = true
        }
    }

    Component.onCompleted: root._syncXdgDirs()

    Component.onDestruction: {
        root._destroyed = true
        refreshTimeout.stop()
        dfRestartTimer.stop()
        lsblkRestartTimer.stop()
        removableRestartTimer.stop()
        removableTimer.stop()
        if (dfProc.running)          dfProc.running          = false
        if (lsblkProc.running)       lsblkProc.running       = false
        if (removableProc.running)   removableProc.running   = false
        if (xdgUpdateProc.running)   xdgUpdateProc.running   = false
        if (ejectProc.running)       ejectProc.running       = false
    }
}
