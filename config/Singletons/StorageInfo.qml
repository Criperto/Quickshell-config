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
        root._xdgSnapshotTaken = false
        dfProc.running = true
        lsblkProc.running = true
        xdgFile.reload()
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

    // ── XDG User Dirs ────────────────────────────────────────────────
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
    readonly property string _xdgFilePath:
        (Quickshell.env("HOME") || "") + "/.config/user-dirs.dirs"

    property var _xdgDefaults: ({})
    property var _xdgParsed: ({})

    FileView {
        id: xdgFile
        path: root._xdgFilePath
        preload: true
        watchChanges: true
        printErrors: false
        onLoaded: root._parseXdg(text())
        onFileChanged: reload()
    }

    function _parseXdg(raw) {
        var dirs = {}
        var home = Quickshell.env("HOME") || ""
        var lines = (raw || "").split("\n")
        for (var i = 0; i < lines.length; i++) {
            var line = lines[i].trim()
            var match = line.match(/^XDG_([A-Z_]+)_DIR\s*=\s*"([^"]+)"/)
            if (!match) continue
            var val = match[2].replace(/\$HOME/g, home).replace(/\$\{HOME\}/g, home)
            dirs[match[1]] = val
        }
        root._xdgParsed = dirs

        if (!root._xdgSnapshotTaken && raw && raw.trim() !== "" && Object.keys(dirs).length > 0) {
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
        var orig = root._xdgOriginals[key]
        if (orig !== undefined && orig !== "") {
            root.setXdgDir(key, orig)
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
        var raw = xdgFile.text()
        var search = "XDG_" + key + "_DIR="
        var newLine = search + "\"" + stored + "\""
        if (raw.indexOf(search) >= 0) {
            raw = raw.replace(new RegExp(search + "\"[^\"]*\"", ""), newLine)
        } else {
            raw = raw.trimEnd() + "\n" + newLine + "\n"
        }
        xdgFile.setText(raw)
        xdgUpdateKey = key
        xdgUpdatePath = newPath
        xdgUpdateProc.running = false
        xdgUpdateProc.running = true
        root._parseXdg(raw)
    }

    property string xdgUpdateKey: ""
    property string xdgUpdatePath: ""

    Process {
        id: xdgUpdateProc
        running: false
        command: ["sh", "-c",
            "xdg-user-dirs-update --set " + root.xdgUpdateKey
            + " " + root.xdgUpdatePath + " 2>/dev/null"]
    }

    Timer {
        id: _xdgInitTimer
        interval: 200; repeat: false; running: true
        onTriggered: {
            if (root.xdgDirs.length === 0) root._parseXdg(xdgFile.text())
        }
    }
}
