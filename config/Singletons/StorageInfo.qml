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

Singleton {
    id: root

    property var rootDisk: null
    property var secondaryDisks: []

    property bool _refreshing: false

    function refresh() {
        if (root._refreshing) return
        root._refreshing = true
        root._dfReady = false
        root._lsblkReady = false
        root.rootDisk = null
        root.secondaryDisks = []
        dfProc.running = true
        lsblkProc.running = true
        refreshTimeout.restart()
    }

    // ── Safety timer: fuerza merge si un proceso nunca responde ──────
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

    // ── Internos ─────────────────────────────────────────────────────

    property var _disks: []
    property var _usedMap: ({})
    property bool _dfReady: false
    property bool _lsblkReady: false

    // ── Process: df (uso por partición, en bytes) ───────────────────
    Process {
        id: dfProc
        running: false
        command: ["sh", "-c",
            "df -B1 --output=source,fstype,target,size,used,avail,pcent 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                var map = ({})
                var lines = text.split("\n")
                for (var i = 1; i < lines.length; i++) {  // skip header localizado
                    var line = lines[i].trim()
                    if (line === "") continue
                    var parts = line.split(/\s+/)
                    if (parts.length < 7) continue
                    var source = parts[0]
                    if (source.indexOf("/dev/") !== 0) continue
                    var name = source.replace("/dev/", "")
                    var used = Number(parts[4]) || 0
                    map[name] = used
                }
                root._usedMap = map
                root._dfReady = true
                root._merge()
            }
        }
    }

    // ── Process: lsblk (árbol de discos y particiones, en bytes) ────
    Process {
        id: lsblkProc
        running: false
        command: ["sh", "-c",
            "lsblk -J -b -o NAME,SIZE,TYPE,LABEL,MODEL,MOUNTPOINT,TRAN,ROTA,PARTLABEL 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var arr = JSON.parse(text).blockdevices || []
                    var disks = []
                    for (var i = 0; i < arr.length; i++) {
                        var blk = arr[i]
                        if (blk.type !== "disk") continue
                        var dname = blk.name || ""
                        if (dname.indexOf("zram") === 0) continue
                        if (dname.indexOf("loop") === 0) continue

                        var diskModel = (blk.model || "").trim()
                        var diskTransport = blk.tran || ""
                        var diskIsSSD = blk.rota === false || blk.rota === 0 || blk.rota === "0"
                        var diskTotalBytes = Number(blk.size) || 0
                        var diskLabel = blk.partlabel || blk.label || ""

                        var partitions = []

                        // El disco mismo puede tener filesystem (raro, whole-disk)
                        var blkMount = blk.mountpoint || ""
                        if (blkMount !== "" && blkMount.indexOf("[SWAP]") !== 0) {
                            partitions.push({
                                partName: dname,
                                mountpoint: blkMount,
                                label: blk.label || blk.partlabel || ""
                            })
                        }

                        // Hijos (particiones)
                        var children = blk.children || []
                        for (var j = 0; j < children.length; j++) {
                            var child = children[j]
                            var cmount = child.mountpoint || ""
                            if (cmount === "" || cmount.indexOf("[SWAP]") === 0) continue
                            partitions.push({
                                partName: child.name || "",
                                mountpoint: cmount,
                                label: child.label || child.partlabel || ""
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

    // ── Merge: combina df + lsblk ───────────────────────────────────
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
                if (p.mountpoint !== "") {
                    mountpoints.push(p.mountpoint)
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
                availBytes: disk.totalBytes - usedBytes,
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
}
